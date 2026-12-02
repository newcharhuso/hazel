#!/usr/bin/env python3
"""Records incoming desktop notifications for the sidebar.

Noctalia only saves its own history when a keyring is running, and offers plugins no way to read it.
The list is kept in the runtime directory: private to the user, in memory, gone at reboot.
"""
import ctypes, json, os, signal, subprocess, threading, time

PATH = os.path.join(os.environ.get("XDG_RUNTIME_DIR", f"/run/user/{os.getuid()}"), "hazel-notifications.json")
MATCH = "type='method_call',interface='org.freedesktop.Notifications',member='Notify'"


def die_with_parent():
    ctypes.CDLL(None).prctl(1, signal.SIGTERM)  # PR_SET_PDEATHSIG


def load():
    try:
        with open(PATH) as f:
            return json.load(f)
    except (OSError, ValueError):
        return []


def record(message):
    app, replaces, _icon, summary, body, _actions, hints, _timeout = message["payload"]["data"]
    if hints.get("transient", {}).get("data"):
        return False
    entries = load()
    if replaces:
        entries = [e for e in entries if not (e["app"] == app and e["replaces"] in (replaces, 0) and e["summary"] == summary)]
    entries.insert(0, {"app": app, "summary": summary, "body": body[:600], "replaces": replaces, "ms": int(time.time() * 1000)})
    temp = PATH + ".new"
    with open(os.open(temp, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "w") as f:
        json.dump(entries[:50], f)
    os.replace(temp, PATH)
    return True


def follow_parent(parent=os.getppid()):
    """Ends with whatever started this, even if that was killed; busctl then goes with us."""
    while os.getppid() == parent:
        time.sleep(5)
    os._exit(0)


threading.Thread(target=follow_parent, daemon=True).start()
bus = subprocess.Popen(["busctl", "--user", "monitor", "--json=short", "--match=" + MATCH],
                       stdout=subprocess.PIPE, text=True, preexec_fn=die_with_parent)
for line in bus.stdout:
    try:
        if record(json.loads(line)):
            print("new", flush=True)
    except (ValueError, KeyError, TypeError):
        pass
