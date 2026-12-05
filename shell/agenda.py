#!/usr/bin/env python3
"""Events from iCalendar files, with nothing but the standard library.

    agenda.py list FROM TO PATH...   events on the days FROM up to TO (YYYY-MM-DD), as JSON; a PATH is a
                                     file or a folder of .ics files
    agenda.py import FOLDER          pick .ics files and keep copies of them in FOLDER
    agenda.py subscribe FOLDER       follow the calendar address given on standard input
    agenda.py refresh FOLDER         fetch the followed calendars again
    agenda.py unsubscribe FOLDER ID  stop following one
    agenda.py feeds FOLDER           the followed calendars, as JSON

A followed address is a secret that gives read access to the calendar: it is read from standard input,
never printed, and kept with the fetched copies in FOLDER/subscribed, readable only by you.
"""
import calendar
import contextlib
import fcntl
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import urllib.error
import urllib.parse
import urllib.request
from datetime import date, datetime, time, timedelta, timezone
from zoneinfo import ZoneInfo

LIMIT = 20 * 1024 * 1024  # a larger file is not a calendar anyone typed
BIRTHDAYS = re.compile(r"birthday|geburtstag|do\u011fum ?g\u00fcn", re.I)
STEPS = 6000              # repetitions looked at for one event
DAYS = "MO TU WE TH FR SA SU".split()


def lines(text):
    """Content lines, with the folded ones joined."""
    return re.sub(r"\r?\n[ \t]", "", text).splitlines()


def split(line):
    """NAME;PARAM=x:value as (name, params, value); a colon inside quotes belongs to a parameter."""
    quoted = False
    for at, c in enumerate(line):
        if c == '"':
            quoted = not quoted
        elif c == ":" and not quoted:
            name, *rest = line[:at].split(";")
            params = dict(p.split("=", 1) for p in rest if "=" in p)
            return name.upper(), {k.upper(): v.strip('"') for k, v in params.items()}, line[at + 1:]
    return "", {}, ""


def text(value):
    return re.sub(r"\\(.)", lambda m: "\n" if m[1] in "nN" else m[1], value).strip()


def moment(value, params):
    """A date for a whole-day value, otherwise a datetime that knows its zone (none: this computer's)."""
    value = value.strip()
    if len(value) == 8:
        return datetime.strptime(value, "%Y%m%d").date()
    found = datetime.strptime(value[:15], "%Y%m%dT%H%M%S")
    if value.endswith("Z"):
        return found.replace(tzinfo=timezone.utc)
    try:
        return found.replace(tzinfo=ZoneInfo(params["TZID"])) if "TZID" in params else found
    except (KeyError, ValueError, OSError):
        return found


def duration(value):
    m = re.fullmatch(r"([+-]?)P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?", value.strip())
    if not m:
        return timedelta()
    w, d, h, n, s = (int(x or 0) for x in m.groups()[1:])
    return timedelta(weeks=w, days=d, hours=h, minutes=n, seconds=s) * (-1 if m[1] == "-" else 1)


def events(content):
    found, current, depth = [], None, 0
    for line in lines(content):
        name, params, value = split(line)
        if name == "BEGIN":
            if value.upper() == "VEVENT" and current is None:
                current = {"extra": [], "skip": []}
            elif current is not None:
                depth += 1  # an alarm inside the event
        elif name == "END":
            if current is not None and depth:
                depth -= 1
            elif current is not None and value.upper() == "VEVENT":
                found.append(current)
                current = None
        elif current is None or depth:
            continue
        else:
            try:
                if name in ("DTSTART", "DTEND", "RECURRENCE-ID"):
                    current[name] = moment(value, params)
                elif name in ("EXDATE", "RDATE"):
                    current["skip" if name == "EXDATE" else "extra"] += [moment(v.split("/")[0], params) for v in value.split(",")]
                elif name == "DURATION":
                    current[name] = duration(value)
                elif name == "CATEGORIES":
                    current.setdefault(name, []).extend(filter(None, (text(v) for v in re.split(r"(?<!\\),", value))))
                elif name in ("SUMMARY", "LOCATION", "UID", "STATUS"):
                    current[name] = text(value)
                elif name == "RRULE":
                    current[name] = dict(p.split("=", 1) for p in value.upper().split(";") if "=" in p)
            except ValueError:
                pass
    return [e for e in found if "DTSTART" in e]


def day_of(value):
    return value.date() if isinstance(value, datetime) else value


def month_days(year, month, by_day, by_month_day, fallback):
    """The days of one month that BYDAY and BYMONTHDAY name."""
    last = calendar.monthrange(year, month)[1]
    chosen = None
    if by_month_day:
        chosen = {d if d > 0 else last + 1 + d for d in by_month_day}
    if by_day:
        named = set()
        for nth, weekday in by_day:
            all_of = [d for d in range(1, last + 1) if date(year, month, d).weekday() == weekday]
            if not nth:
                named.update(all_of)
            elif -len(all_of) <= nth <= len(all_of):
                named.add(all_of[nth - 1 if nth > 0 else nth])
        chosen = named if chosen is None else chosen & named
    if chosen is None:
        chosen = {fallback}
    return [date(year, month, d) for d in sorted(chosen) if 1 <= d <= last]


def repeats(start, rule, until_day):
    """The days a rule gives, first one included, in order. Rules beyond the common ones give only the first."""
    first = day_of(start)
    frequency = rule.get("FREQ")
    if frequency not in ("DAILY", "WEEKLY", "MONTHLY", "YEARLY") or {"BYWEEKNO", "BYYEARDAY", "BYHOUR", "BYMINUTE"} & set(rule):
        yield first
        return
    interval = max(int(rule.get("INTERVAL", 1)), 1)
    count = int(rule["COUNT"]) if "COUNT" in rule else None
    end = until_day
    if "UNTIL" in rule:
        value = moment(rule["UNTIL"], {})
        if isinstance(value, datetime) and value.tzinfo:
            value = value.astimezone(start.tzinfo if isinstance(start, datetime) else None)
        end = min(end, day_of(value))
    by_day = []
    for item in filter(None, rule.get("BYDAY", "").split(",")):
        m = re.fullmatch(r"([+-]?\d+)?(MO|TU|WE|TH|FR|SA|SU)", item)
        if m:
            by_day.append((int(m[1] or 0), DAYS.index(m[2])))
    by_month_day = [int(v) for v in rule.get("BYMONTHDAY", "").split(",") if v]
    by_month = [int(v) for v in rule.get("BYMONTH", "").split(",") if v]
    positions = [int(v) for v in rule.get("BYSETPOS", "").split(",") if v]
    week_start = DAYS.index(rule.get("WKST", "MO")) if rule.get("WKST", "MO") in DAYS else 0
    given = 0
    for step in range(STEPS):
        if frequency == "DAILY":
            begin = first + timedelta(days=step * interval)
            found = [begin]
            if by_day and begin.weekday() not in {w for _, w in by_day}:
                found = []
        elif frequency == "WEEKLY":
            begin = first - timedelta(days=(first.weekday() - week_start) % 7) + timedelta(weeks=step * interval)
            weekdays = {w for _, w in by_day} or {first.weekday()}
            found = sorted(begin + timedelta(days=(w - week_start) % 7) for w in weekdays)
        elif frequency == "MONTHLY":
            months = first.month - 1 + step * interval
            year, month = first.year + months // 12, months % 12 + 1
            begin = date(year, month, 1)
            found = month_days(year, month, by_day, by_month_day, first.day)
        else:
            year = first.year + step * interval
            begin = date(year, 1, 1)
            found = [d for month in sorted(by_month or [first.month]) for d in month_days(year, month, by_day, by_month_day, first.day)]
        if begin > end:
            return
        if by_month and frequency != "YEARLY":
            found = [d for d in found if d.month in by_month]
        if positions:
            found = sorted({found[p - 1 if p > 0 else p] for p in positions if -len(found) <= p <= len(found) and p})
        for d in found:
            if d < first:
                continue
            if d > end or (count is not None and given >= count):
                return
            given += 1
            yield d


def occurrences(event, replaced, start_day, end_day):
    """(start, end) of every time the event happens on a day in [start_day, end_day)."""
    start = event["DTSTART"]
    whole = not isinstance(start, datetime)
    if "DTEND" in event and type(event["DTEND"]) is type(start):
        length = event["DTEND"] - start
    else:
        length = event.get("DURATION", timedelta(days=1) if whole else timedelta())
    spare = timedelta(days=length.days + 2)

    def at(d):
        return d if whole else datetime.combine(d, start.timetz())

    if "RRULE" in event:
        starts = [at(d) for d in repeats(start, event["RRULE"], end_day + timedelta(days=1)) if d >= start_day - spare]
    else:
        starts = [start]
    starts += event["extra"]
    skipped = {day_of(v) for v in event["skip"]} | replaced
    for s in starts:
        if "RECURRENCE-ID" not in event and day_of(s) in skipped:
            continue
        finish = s + length
        if not whole:
            # shown in this computer's time
            s, finish = s.astimezone(), finish.astimezone()
        yield s, finish


def listing(first, last, paths):
    files = []
    for path in paths:
        if os.path.isdir(path):
            for folder, _, names in os.walk(path):
                files += [os.path.join(folder, n) for n in names if n.lower().endswith(".ics")]
        elif os.path.isfile(path):
            files.append(path)
    out, seen, unread = [], {}, []
    for file in sorted(set(files))[:2000]:
        try:
            if os.path.getsize(file) > LIMIT:
                raise OSError("too large")
            with open(file, encoding="utf-8-sig", errors="replace") as f:
                content = f.read()
            found = events(content)
            # a calendar of birthdays says so in its name, not on each event
            if BIRTHDAYS.search(os.path.basename(file) + " " + calendar_name(content)):
                for e in found:
                    e.setdefault("CATEGORIES", []).append("Birthday")
        except OSError:
            unread.append(os.path.basename(file))
            continue
        moved = {}
        for e in found:
            if "RECURRENCE-ID" in e:
                moved.setdefault(e.get("UID"), set()).add(day_of(e["RECURRENCE-ID"]))
        for e in found:
            if e.get("STATUS", "").upper() == "CANCELLED":
                continue
            try:
                for s, finish in occurrences(e, moved.get(e.get("UID"), set()) if "RRULE" in e else set(), first, last):
                    whole = not isinstance(s, datetime)
                    # the end of a whole-day event is the day after it; a timed one ending at midnight ends the day before
                    final = finish - timedelta(days=1) if whole else (finish - timedelta(seconds=1) if finish > s else s)
                    d = max(day_of(s), first)
                    while d <= min(max(day_of(final), day_of(s)), last - timedelta(days=1)):
                        entry = (d.isoformat(), "" if whole or d != day_of(s) else s.strftime("%H:%M"),
                                 "" if whole or d != day_of(final) or finish == s else finish.strftime("%H:%M"),
                                 e.get("SUMMARY", "(no title)"), e.get("LOCATION", ""), ", ".join(e.get("CATEGORIES", [])))
                        if entry not in seen:
                            seen[entry] = dict(zip(("date", "start", "end", "title", "place", "tags"), entry), files=[])
                            out.append(seen[entry])
                        if file not in seen[entry]["files"]:
                            seen[entry]["files"].append(file)
                        d += timedelta(days=1)
            except (ValueError, OverflowError, TypeError):
                continue
    held = len(out)
    out = merge(out)
    out.sort(key=lambda e: (e["date"], e["start"], e["title"]))
    return {"events": out, "copies": held - len(out), "files": len(files), "unread": unread, "paths": sorted(set(files)),
            "missing": [p for p in paths if not os.path.exists(p)]}


def calendar_name(content):
    m = re.search(r"^X-WR-CALNAME[^:\r\n]*:(.*?)\r?$", content, re.M)
    return text(m[1]) if m else ""


def merge(entries):
    """One entry for an event that several calendars hold: same day, times and title, and no two places."""
    out, known = [], {}
    for entry in entries:
        same = known.setdefault((entry["date"], entry["start"], entry["end"], entry["title"].strip()), [])
        for kept in same:
            if not kept["place"] or not entry["place"] or kept["place"] == entry["place"]:
                kept["place"] = kept["place"] or entry["place"]
                tags = [t for e in (kept, entry) for t in e["tags"].split(", ") if t]
                kept["tags"] = ", ".join(dict.fromkeys(tags))
                kept["files"] = list(dict.fromkeys(kept["files"] + entry["files"]))
                break
        else:
            same.append(entry)
            out.append(entry)
    return out


# ---- followed calendars

class Refused(Exception):
    """Something to tell the user; never holds the address."""


class OnlySecure(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, request, fp, code, message, headers, address):
        if not address.lower().startswith("https://"):
            raise Refused("the server sent the address somewhere insecure")
        return super().redirect_request(request, fp, code, message, headers, address)


def fetch(address):
    try:
        request = urllib.request.Request(address, headers={"User-Agent": "Hazel calendar", "Cache-Control": "no-cache"})
        with urllib.request.build_opener(OnlySecure).open(request, timeout=30) as answer:
            data = answer.read(LIMIT + 1)
    except urllib.error.HTTPError as error:
        raise Refused("the address was not found; copy it again" if error.code in (401, 403, 404)
                      else f"the server answered {error.code}") from None
    except Refused:
        raise
    except Exception:  # their messages can quote the address
        raise Refused("could not reach the server") from None
    if len(data) > LIMIT:
        raise Refused("the calendar is too large")
    if not data.lstrip(b"\xef\xbb\xbf \r\n").startswith(b"BEGIN:VCALENDAR"):
        raise Refused("that is not a calendar; use the secret address in iCal format")
    return data


def store(path, data):
    """Written whole or not at all, and readable only by its owner."""
    handle, name = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".new-")
    with os.fdopen(handle, "wb") as f:
        f.write(data)
    os.replace(name, path)


@contextlib.contextmanager
def followed(folder):
    """The list of followed calendars, held by one process at a time and saved at the end."""
    sub = os.path.join(folder, "subscribed")
    os.makedirs(sub, mode=0o700, exist_ok=True)
    with open(os.path.join(sub, ".lock"), "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        index = os.path.join(sub, "feeds.json")
        try:
            with open(index, encoding="utf-8") as f:
                feeds = json.load(f)
        except FileNotFoundError:
            feeds = {}
        yield sub, feeds
        store(index, json.dumps(feeds, indent=1).encode())


def shown(feeds):
    return [{"id": key, "name": f["name"], "updated": f["updated"], "error": f["error"]} for key, f in feeds.items()]


def update(sub, key, feed):
    try:
        data = fetch(feed["address"])
        store(os.path.join(sub, key + ".ics"), data)
        name = calendar_name(data.decode("utf-8", "replace"))
        feed.update(name=name or feed["name"], updated=int(datetime.now().timestamp()), error="")
    except Refused as why:
        feed["error"] = str(why)  # the copy fetched before stays
    except OSError:
        feed["error"] = "could not save the calendar"


def subscribe(folder, address):
    address = re.sub(r"^webcals?://", "https://", address.strip(), flags=re.I)
    parts = urllib.parse.urlsplit(address)
    if parts.scheme.lower() != "https" or not parts.hostname:
        return {"ok": False, "error": "paste an address that starts with https://"}
    key = hashlib.sha256(address.encode()).hexdigest()[:16]
    with followed(folder) as (sub, feeds):
        feed = dict(feeds.get(key) or {"address": address, "name": parts.hostname, "updated": 0, "error": ""})
        update(sub, key, feed)
        if feed["error"]:
            return {"ok": False, "error": feed["error"]}
        feeds[key] = feed
    return {"ok": True, "error": ""}


def refresh(folder):
    with followed(folder) as (sub, feeds):
        for key, feed in feeds.items():
            update(sub, key, feed)
        return shown(feeds)


def unsubscribe(folder, key):
    with followed(folder) as (sub, feeds):
        if feeds.pop(key, None) is not None:
            with contextlib.suppress(FileNotFoundError):
                os.remove(os.path.join(sub, key + ".ics"))
        return shown(feeds)


def feeds_of(folder):
    try:
        with open(os.path.join(folder, "subscribed", "feeds.json"), encoding="utf-8") as f:
            return shown(json.load(f))
    except FileNotFoundError:
        return []


def tell(message):
    subprocess.run(["notify-send", "-a", "Hazel", "Calendar", message])


def bring(folder):
    if shutil.which("kdialog"):
        argv = ["kdialog", "--getopenfilename", os.path.expanduser("~"), "*.ics|Calendar files", "--multiple", "--separate-output"]
    else:
        argv = ["zenity", "--file-selection", "--multiple", "--separator=\n", "--file-filter=Calendar files | *.ics"]
    done = subprocess.run(argv, capture_output=True, text=True)
    picked = [p for p in done.stdout.splitlines() if p] if done.returncode == 0 else []
    if not picked:
        return 0
    os.makedirs(folder, mode=0o700, exist_ok=True)
    taken, count, refused = 0, 0, 0
    for path in picked:
        try:
            if os.path.getsize(path) > LIMIT:
                raise OSError("too large")
            with open(path, encoding="utf-8-sig", errors="replace") as f:
                content = f.read()
            if "BEGIN:VCALENDAR" not in content:
                raise OSError("not a calendar")
            name = os.path.basename(path)
            if not name.lower().endswith(".ics"):
                name += ".ics"
            target = os.path.join(folder, name)  # a file of the same name is a newer export of it
            shutil.copyfile(path, target)
            os.chmod(target, 0o600)
            taken += 1
            count += len(events(content))
        except OSError:
            refused += 1
    note = f"Imported {count} events from {taken} file{'s' * (taken != 1)}" if taken else "Nothing was imported"
    tell(note + (f"; {refused} could not be read as a calendar" if refused else ""))
    return int(not taken)


def main(args):
    if len(args) >= 3 and args[0] == "list":
        print(json.dumps(listing(date.fromisoformat(args[1]), date.fromisoformat(args[2]), args[3:])))
        return 0
    if len(args) == 2 and args[0] == "import":
        return bring(args[1])
    answers = {("subscribe", 2): lambda: subscribe(args[1], sys.stdin.readline()), ("refresh", 2): lambda: refresh(args[1]),
               ("unsubscribe", 3): lambda: unsubscribe(args[1], args[2]), ("feeds", 2): lambda: feeds_of(args[1])}
    if args and (args[0], len(args)) in answers:
        print(json.dumps(answers[args[0], len(args)]()))
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
