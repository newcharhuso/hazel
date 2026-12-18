#!/usr/bin/env python3
"""Heroic's download queue, and pause / resume / move up / remove, through a debug port.

  heroic.py status              -> {"ok": true, "state": "running"|"paused"|"idle", "queue": [app, ...]} or {"ok": false}
  heroic.py do ACTION APP       -> {"ok": true|false}      ACTION: pause resume up remove

Needs Heroic started with --remote-debugging-port=8081 (docs/details.md). The port only listens on this machine.
The calls are the ones Heroic's own window makes. Removing keeps what has been downloaded. Standard library only."""
import json
import re
import struct
import sys

from steam import evaluate

PORT = 8081

# Heroic has one pause for the whole queue, so pause and resume act on whatever is at its head.
STATUS = """(async () => {
  const q = await window.api.getDMQueueInformation();
  return JSON.stringify({ ok: true, state: q.state, queue: q.elements.map(e => e.params.appName) });
})()"""
ACTIONS = {
    "pause": "window.api.pauseCurrentDownload();",
    "resume": "window.api.resumeCurrentDownload();",
    "remove": "window.api.cancelQueuedDownload(app, false);",  # false: the files stay
    "up": """const q = await window.api.getDMQueueInformation(), at = q.elements.findIndex(e => e.params.appName === app);
             if (at > 0) window.api.reorderDMQueueItem(app, q.elements[at - 1].params.appName, 'before');""",
}


def run(expression):
    # Heroic's own window is the page loaded from its files.
    return evaluate(expression, PORT, lambda item: item.get("type") == "page" and item.get("url", "").startswith("file:"))


def main():
    args = sys.argv[1:]
    try:
        if args[:1] == ["status"]:
            print(run(STATUS))
        elif args[:1] == ["do"] and len(args) == 3 and args[1] in ACTIONS and re.fullmatch(r"[A-Za-z0-9._-]+", args[2]):
            run("(async () => { const app = %s; %s return 'done'; })()" % (json.dumps(args[2]), ACTIONS[args[1]]))
            print(json.dumps({"ok": True}))
        else:
            print(json.dumps({"ok": False}))
    except (OSError, ValueError, KeyError, IndexError, struct.error):
        print(json.dumps({"ok": False}))


if __name__ == "__main__":
    main()
