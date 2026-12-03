#!/usr/bin/env python3
"""Events from iCalendar files, with nothing but the standard library.

    agenda.py list FROM TO PATH...   events on the days FROM up to TO (YYYY-MM-DD), as JSON; a PATH is a
                                     file or a folder of .ics files
    agenda.py import FOLDER          pick .ics files and keep copies of them in FOLDER
"""
import calendar
import json
import os
import re
import shutil
import subprocess
import sys
from datetime import date, datetime, time, timedelta, timezone
from zoneinfo import ZoneInfo

LIMIT = 20 * 1024 * 1024  # a larger file is not a calendar anyone typed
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
    out, seen, unread = [], set(), []
    for file in sorted(set(files))[:2000]:
        try:
            if os.path.getsize(file) > LIMIT:
                raise OSError("too large")
            with open(file, encoding="utf-8-sig", errors="replace") as f:
                found = events(f.read())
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
                                 e.get("SUMMARY", "(no title)"), e.get("LOCATION", ""))
                        if entry not in seen:
                            seen.add(entry)
                            out.append(dict(zip(("date", "start", "end", "title", "place"), entry)))
                        d += timedelta(days=1)
            except (ValueError, OverflowError, TypeError):
                continue
    out.sort(key=lambda e: (e["date"], e["start"], e["title"]))
    return {"events": out, "files": len(files), "unread": unread}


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
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
