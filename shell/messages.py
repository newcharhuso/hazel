#!/usr/bin/env python3
"""The phone's text messages through KDE Connect, for as long as the Messages menu is open.

    messages.py [DEVICE]     without one, the first reachable device that offers messages

Commands arrive on standard input and what there is to show leaves on standard output, one JSON object a line:

    {"open": THREAD}                 show a conversation; {"open": null} for none
    {"older": true}                  more of its history
    {"send": TEXT, "thread": THREAD} write in the open conversation; a THREAD of "new:NUMBER" starts one

    {"people": [...]}                everyone in the contacts, once
    {"threads": [...]}               every conversation, the newest first
    {"became": ID, "thread": ID}     the phone has made a conversation of a new message
    {"thread": ID, "messages": [...], "more": BOOL}
    {"problem": TEXT}                empty once all is well again

Nothing is written to disk and no message is ever printed to the log. An answer counts as sent only once the
phone shows it among the messages.
"""
import ctypes
import json
import os
import quopri
import re
import selectors
import signal
import subprocess
import sys
import time

SERVICE = "org.kde.kdeconnect"
DEVICE = "org.kde.kdeconnect.device"
TALK = DEVICE + ".conversations"
SENT, DRAFT, OUTBOX, FAILED, QUEUED = 2, 3, 4, 5, 6  # Android's message types; 1 is a received one
PAGE = 40
PATIENCE = 45  # seconds for the phone to show an answer


def path(device):
    return f"/modules/kdeconnect/devices/{device}"


def busctl(*args):
    """The reply's data. The error never repeats the arguments, which may hold a message."""
    try:
        done = subprocess.run(["busctl", "--user", "--json=short", "call", SERVICE, *args], capture_output=True, text=True, timeout=15)
    except subprocess.TimeoutExpired:
        raise OSError("KDE Connect did not answer") from None
    if done.returncode:
        raise OSError("KDE Connect refused the request")
    return json.loads(done.stdout)["data"] if done.stdout.strip() else []


def talk(device, method, *args):
    return busctl(path(device), TALK, method, *args)


def reachable():
    done = subprocess.run(["kdeconnect-cli", "-a", "--id-only"], capture_output=True, text=True, timeout=15)
    for device in done.stdout.split():
        try:
            if busctl(path(device), DEVICE, "hasPlugin", "s", "kdeconnect_sms")[0]:
                return device
        except (OSError, ValueError, IndexError):
            pass
    return ""


# ---- names for numbers, from the contacts KDE Connect keeps

def key_of(address):
    """Numbers are compared by their last digits, so that +43 660… and 0660… are the same."""
    digits = re.sub(r"\D", "", address)
    if len(digits) >= 7 and re.fullmatch(r"[+\d\s()/.-]+", address):
        return digits[-9:]
    return address.strip().lower()


def card(content):
    """(name, numbers) of one vCard."""
    content = re.sub(r"=\r?\n", "", content) if "QUOTED-PRINTABLE" in content else content
    content = re.sub(r"\r?\n[ \t]", "", content)
    name, numbers = "", []
    for line in content.splitlines():
        head, _, value = line.partition(":")
        field = head.split(";")[0].upper()
        if field == "FN":
            if "QUOTED-PRINTABLE" in head.upper():
                value = quopri.decodestring(value.encode()).decode("utf-8", "replace")
            name = value.replace("\\,", ",").replace("\\;", ";").strip()
        elif field == "TEL":
            numbers.append(value.removeprefix("tel:"))
    return name, numbers


def contacts(device):
    """(name, number) of everyone, by name; one entry for each number."""
    data = os.environ.get("XDG_DATA_HOME") or os.path.expanduser("~/.local/share")
    folder = os.path.join(data, "kpeoplevcard", "kdeconnect-" + device)
    found = {}
    try:
        files = sorted(os.listdir(folder))
    except OSError:
        return []
    for file in files:
        if file.lower().endswith((".vcf", ".vcard")):
            try:
                with open(os.path.join(folder, file), encoding="utf-8", errors="replace") as f:
                    name, numbers = card(f.read(200_000))
            except OSError:
                continue
            if name:
                found.update({key_of(n): (name, n.strip()) for n in numbers if n.strip()})
    return sorted(found.values(), key=lambda person: person[0].casefold())


def dialled(number):
    """A number as it is sent to the phone, or nothing if it is not one."""
    plain = re.sub(r"[\s()/.-]", "", number)
    return plain if re.fullmatch(r"\+?\d{3,20}", plain) else ""


# ---- messages

def message(variant):
    """KDE Connect's (isa(s)xiixixa(xsss)) as something with names."""
    event, body, addresses, date, kind, read, thread, uid, _, attached = variant["data"]
    return {"thread": str(thread), "key": f"{uid}:{date}", "text": body, "when": date, "type": kind, "read": bool(read),
            "addresses": [a[0] for a in addresses], "group": bool(event & 2) or len(addresses) > 1, "files": len(attached)}


class Messages:
    def __init__(self, device, say=None):
        self.device = device
        self.say = say or self.write
        everyone = contacts(device)
        self.names = {key_of(number): name for name, number in everyone}
        self.people = [{"name": name, "number": dialled(number), "key": key_of(number)} for name, number in everyone if dialled(number)]
        self.latest = {}   # thread to its newest message
        self.history = {}  # thread to {key: message}
        self.open = None
        self.asked = PAGE
        self.waiting = []  # answers the phone has not shown yet
        self.shown = {}    # what was last said, to say only what changed
        self.due = {"list": 0, "threads": 0, "history": 0}

    def write(self, thing):
        print(json.dumps(thing), flush=True)

    def tell(self, kind, thing):
        text = json.dumps(thing)
        if self.shown.get(kind) != text:
            self.shown[kind] = text
            self.say(thing)

    def name(self, address):
        return self.names.get(key_of(address), address)

    def title(self, m):
        return ", ".join(self.name(a) for a in m["addresses"]) or "Unknown"

    def take(self, m):
        thread = m["thread"]
        if thread not in self.latest or m["when"] >= self.latest[thread]["when"]:
            if m["type"] != DRAFT:
                self.latest[thread] = m
        if thread == self.open and m["type"] != DRAFT:
            self.history.setdefault(thread, {})[m["key"]] = m

    def threads(self):
        out = []
        for m in sorted(self.latest.values(), key=lambda m: -m["when"]):
            mine = m["type"] != 1
            words = " ".join(m["text"].split()) or ("Attachment" if m["files"] else "")
            out.append({"id": m["thread"], "title": self.title(m), "preview": ("You: " if mine else "") + words[:160],
                        "when": m["when"], "unread": not mine and not m["read"], "group": m["group"],
                        "numbers": [re.sub(r"\D", "", a) for a in m["addresses"]], "keys": [key_of(a) for a in m["addresses"]]})
        return out

    def conversation(self):
        found = sorted(self.history.get(self.open, {}).values(), key=lambda m: -m["when"])
        out = [{"key": w["key"], "mine": True, "text": w["text"], "when": w["since"], "from": "", "files": 0, "state": w["state"]}
               for w in self.waiting if w["thread"] == self.open]
        for m in found[:self.asked]:
            mine = m["type"] != 1
            out.append({"key": m["key"], "mine": mine, "text": m["text"], "when": m["when"], "files": m["files"],
                        "from": self.name(m["addresses"][0]) if m["group"] and not mine and m["addresses"] else "",
                        "state": "failed" if m["type"] == FAILED else "sending" if m["type"] in (OUTBOX, QUEUED) else ""})
        out.sort(key=lambda m: -m["when"])  # one that failed stays where it was written
        return {"thread": self.open, "messages": out, "more": len(found) >= self.asked}

    def made(self, w):
        """The conversation the phone made of a new message, with that message."""
        wanted = key_of(w["thread"].removeprefix("new:"))
        for thread, m in self.latest.items():
            if not m["group"] and [key_of(a) for a in m["addresses"]] == [wanted] and self.is_answer(w, m):
                return thread, m
        return None

    def is_answer(self, w, m):
        return (m["key"] not in w["before"] and m["type"] != 1
                and m["text"].strip() == w["text"].strip() and m["when"] >= w["since"] - 600_000)

    def confirm(self, now):
        """Lets go of the messages the phone now shows."""
        used = set()
        for w in list(self.waiting):
            if w["thread"].startswith("new:"):
                found = self.made(w)
            else:
                found = next(((w["thread"], m) for m in self.history.get(w["thread"], {}).values() if m["key"] not in used and self.is_answer(w, m)), None)
            if not found:
                if w["state"] == "sending" and now - w["since"] / 1000 > PATIENCE:
                    w["state"] = "unconfirmed"
                continue
            thread, m = found
            used.add(m["key"])
            self.waiting.remove(w)
            if w["thread"].startswith("new:"):
                self.move(w["thread"], thread, m)

    def move(self, draft, thread, first):
        """What was a new message goes on as the conversation the phone made of it."""
        for other in self.waiting:
            if other["thread"] == draft:
                other["thread"] = thread
                other["before"].add(first["key"])
        if self.open == draft:
            self.open, self.asked = thread, PAGE
            self.history.setdefault(thread, {})[first["key"]] = first
            self.shown.pop("conversation", None)
            self.due["history"] = 0
            self.say({"became": draft, "thread": thread})

    def send(self, thread, text):
        new = thread.startswith("new:")
        number = dialled(thread.removeprefix("new:")) if new else ""
        if thread != self.open or not text.strip() or not (number if new else self.history.get(thread)):
            return
        since = int(time.time() * 1000)
        before = {m["key"] for m in self.latest.values()} if new else set(self.history[thread])
        w = {"thread": thread, "text": text, "since": since, "key": f"waiting:{since}:{len(self.waiting)}",
             "before": before, "state": "sending"}
        self.waiting.append(w)
        try:
            if new:
                talk(self.device, "sendWithoutConversation", "avsav", "1", "(s)", number, text, "0")
            else:
                talk(self.device, "replyToConversation", "xsav", thread, text, "0")
        except (OSError, ValueError):
            w["state"] = "failed"
        self.due["history"] = time.time() + 2
        if new:
            self.due["threads"] = time.time() + 3

    def command(self, line):
        try:
            asked = json.loads(line)
            if "send" in asked:
                self.send(str(asked["thread"]), str(asked["send"]))
            elif "open" in asked:
                self.open = None if asked["open"] is None else str(asked["open"])
                self.asked = PAGE
                self.shown.pop("conversation", None)
                if self.open in self.latest:
                    self.take(self.latest[self.open])
                self.due["history"] = 0
            elif asked.get("older"):
                self.asked += PAGE
                self.due["history"] = 0
        except (ValueError, KeyError, TypeError, AttributeError):
            pass

    def signal(self, line):
        try:
            found = json.loads(line)
            if found.get("member") in ("conversationCreated", "conversationUpdated") and found.get("path") == path(self.device):
                self.take(message(found["payload"]["data"][0]))
        except (ValueError, KeyError, TypeError, IndexError, AttributeError):
            pass

    def tick(self, now):
        try:
            if now >= self.due["threads"]:
                # more often while a new conversation is awaited
                self.due["threads"] = now + (5 if any(w["state"] == "sending" and w["thread"].startswith("new:") for w in self.waiting) else 30)
                talk(self.device, "requestAllConversationThreads")
            if now >= self.due["list"]:
                self.due["list"] = now + 3
                before = self.latest.get(self.open, {}).get("key")
                for variant in talk(self.device, "activeConversations")[0]:
                    self.take(message(variant))
                if self.latest.get(self.open, {}).get("key") != before:
                    self.due["history"] = 0
                self.tell("problem", {"problem": ""})
                self.tell("threads", {"threads": self.threads()})
            if self.open is not None and not self.open.startswith("new:") and now >= self.due["history"]:
                busy = any(w["state"] == "sending" for w in self.waiting)
                self.due["history"] = now + (3 if busy else 20)
                talk(self.device, "requestConversation", "xii", self.open, "0", str(self.asked))
        except (OSError, ValueError, KeyError, TypeError, IndexError):
            self.tell("problem", {"problem": "The phone's messages cannot be reached"})
        self.confirm(now)
        if self.open is not None and (self.open.startswith("new:") or self.history.get(self.open)):
            self.tell("conversation", self.conversation())


def tied():
    """The monitor goes when this process does, however that happens."""
    ctypes.CDLL(None).prctl(1, signal.SIGKILL)  # PR_SET_PDEATHSIG


def run(device):
    messages = Messages(device)
    messages.write({"people": messages.people})
    watch = f"type='signal',interface='{TALK}',path='{path(device)}'"
    monitor = subprocess.Popen(["busctl", "--user", "--json=short", "monitor", f"--match={watch}"],
                               stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                               preexec_fn=tied)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))  # so that the monitor goes too
    waits = selectors.DefaultSelector()
    streams = {sys.stdin.fileno(): messages.command, monitor.stdout.fileno(): messages.signal}
    rest = {fd: b"" for fd in streams}
    for fd in streams:
        waits.register(fd, selectors.EVENT_READ)
    try:
        time.sleep(0.4)  # until the monitor listens
        ticked = 0
        while True:
            ready = waits.select(0.2)
            for event, _ in ready:
                data = os.read(event.fd, 65536)
                if not data:
                    return 0  # the menu closed, or the bus went away
                *whole, rest[event.fd] = (rest[event.fd] + data).split(b"\n")
                for line in whole:
                    streams[event.fd](line.decode("utf-8", "replace"))
            # a history arrives as a burst of signals: shown once it pauses
            if not ready or time.time() - ticked > 1:
                ticked = time.time()
                messages.tick(ticked)
    finally:
        monitor.kill()


def main(args):
    device = args[0] if args and args[0] else reachable()
    if not device:
        print(json.dumps({"problem": "No phone with messages is reachable"}), flush=True)
        sys.stdin.read()
        return 1
    try:
        return run(device)
    except BrokenPipeError:
        return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
