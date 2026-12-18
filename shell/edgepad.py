#!/usr/bin/env python3
"""Touchpad edge gestures for the sidebar. Reads the touchpad's events and prints one line for each thing done:

    volume DELTA      sliding the left edge; DELTA is the change, 1.0 for a slide the whole height of the pad
    brightness DELTA  the same on the right edge
    mute              a tap on the left edge
    switch start      a finger on the bottom edge begins to slide
    switch STEPS      it moved on by STEPS windows (negative: back)
    switch end        and was lifted
    track next|prev   a swipe along the top edge, right or left
    track toggle      a tap on the top edge

The pointer is kept from following the finger: while a gesture goes on, Hyprland is told to leave the touchpad out
(the device's `enabled`), and to take it back when the finger lifts. The events are still read, as the kernel gives
them to every reader. On the left and right edges that is from the first touch; on the top and bottom edges, where
the pad's buttons are, only once the finger has moved, so that a press there still clicks.
Needs read access to the touchpad's /dev/input device (see docs/details.md). No library: the kernel's
input_event records are read as they are. Exits with a message on stderr if there is no readable touchpad.
"""
import fcntl
import os
import re
import select
import signal
import socket
import struct
import sys
import time

EV_SYN, EV_ABS = 0, 3
SYN_REPORT = 0
ABS_MT_SLOT, ABS_MT_POSITION_X, ABS_MT_POSITION_Y, ABS_MT_TRACKING_ID = 0x2F, 0x35, 0x36, 0x39
EVENT = struct.Struct("llHHi")  # seconds, microseconds, type, code, value
EDGE = 0.07       # how much of the pad's width, left and right, is edge
FOOT = 0.14       # and of its height, at the bottom
TAP = 0.3         # seconds; a touch that short, and still, is a tap
STILL = 0.04      # of the pad's size
BEGUN = 0.008     # how far a finger on the top or bottom edge goes before the pointer is held back
STEP = 0.11       # of its width, for one window along the bottom
SWIPE = 0.12      # and for a swipe along the top to skip a track


pad = {"name": "", "held": False}


def hold(on):
    """Has Hyprland leave the touchpad out, or take it back. The name is the one Hyprland knows it by."""
    if on == pad["held"] or not pad["name"]:
        return
    pad["held"] = on
    try:
        where = f'{os.environ["XDG_RUNTIME_DIR"]}/hypr/{os.environ["HYPRLAND_INSTANCE_SIGNATURE"]}/.socket.sock'
        with socket.socket(socket.AF_UNIX) as link:
            link.settimeout(1)
            link.connect(where)
            link.sendall(f'/eval hl.device({{ name = "{pad["name"]}", enabled = {"false" if not on else "true"} }})'.encode())
            link.recv(64)
    except (OSError, KeyError):
        pad["held"] = False # not told; nothing to give back


def touchpad():
    """The event file of the first touchpad that reports positions."""
    text = open("/proc/bus/input/devices").read()
    for block in text.strip().split("\n\n"):
        name = re.search(r'^N: Name="(.*)"', block, re.M)
        handler = re.search(r"event(\d+)", block)
        if name and handler and re.search(r"touchpad", name.group(1), re.I):
            pad["name"] = re.sub(r"\s+", "-", name.group(1).strip().lower())
            return "/dev/input/event" + handler.group(1)
    return None


def span(fd, axis):
    """(minimum, maximum) of an absolute axis: EVIOCGABS."""
    request = 0x80184540 + axis
    buffer = fcntl.ioctl(fd, request, b"\0" * 24)
    _, low, high, *_ = struct.unpack("6i", buffer)
    return low, high


def say(line):
    print(line, flush=True)


def main():
    path = touchpad()
    if not path:
        sys.exit("no touchpad found")
    try:
        fd = os.open(path, os.O_RDONLY)
        (x0, x1), (y0, y1) = span(fd, ABS_MT_POSITION_X), span(fd, ABS_MT_POSITION_Y)
    except OSError as error:
        sys.exit(f"cannot read the touchpad ({error})")
    width, height = max(x1 - x0, 1), max(y1 - y0, 1)

    # The touchpad must never stay left out: whatever ends this gives it back.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))
    slot = 0
    fingers = {}  # slot to {x, y}; the keys are the fingers down now
    now = {}      # the gesture that is going: edge, started, start x/y, last x/y, steps given
    try:
        loop(fd, fingers, now, slot, x0, y0, width, height)
    finally:
        hold(False)


def loop(fd, fingers, now, slot, x0, y0, width, height):
    while True:
        # A touch gives a report every few milliseconds; a long silence with the pad held means one was lost.
        if not select.select([fd], [], [], 1.5)[0]:
            if pad["held"]:
                hold(False)
                now.clear()
            continue
        data = os.read(fd, EVENT.size * 64)
        for at in range(0, len(data) - EVENT.size + 1, EVENT.size):
            _, _, kind, code, value = EVENT.unpack_from(data, at)
            if kind == EV_ABS:
                if code == ABS_MT_SLOT:
                    slot = value
                elif code == ABS_MT_TRACKING_ID:
                    if value < 0:
                        fingers.pop(slot, None)
                    else:
                        fingers[slot] = {}
                elif code == ABS_MT_POSITION_X and slot in fingers:
                    fingers[slot]["x"] = (value - x0) / width
                elif code == ABS_MT_POSITION_Y and slot in fingers:
                    fingers[slot]["y"] = (value - y0) / height
            elif kind == EV_SYN and code == SYN_REPORT:
                follow(fingers, now)


def follow(fingers, now):
    """One report: begin, carry on or end a gesture."""
    down = [f for f in fingers.values() if "x" in f and "y" in f]
    if now and (len(fingers) != 1 or not down):
        # Lifted, or a second finger came: that is the end of it (a palm or a scroll is not ours).
        finish(now, lifted=len(fingers) == 0)
        now.clear()
        return
    if len(fingers) != 1 or not down:
        return
    x, y = down[0]["x"], down[0]["y"]
    if not now:
        inside = min(x, 1 - x) > EDGE
        edge = ("bottom" if y > 1 - FOOT and inside else "top" if y < FOOT and inside
                else "left" if x < EDGE else "right" if x > 1 - EDGE else "")
        if not edge:
            now["edge"] = ""
            return
        now.update(edge=edge, begun=time.monotonic(), x0=x, y0=y, x=x, y=y, steps=0, moved=False, skipped=False, started=False)
        if edge in ("left", "right", "top"):
            hold(True) # a tap there is ours, and no click
        return
    if not now["edge"]:
        return
    if abs(x - now["x0"]) > STILL or abs(y - now["y0"]) > STILL:
        now["moved"] = True
    if now["edge"] in ("top", "bottom") and abs(x - now["x0"]) > BEGUN:
        hold(True)
        if now["edge"] == "bottom" and not now["started"]:
            now["started"] = True # a press on the pad's buttons is not a gesture
            say("switch start")
    if now["edge"] in ("left", "right") and now["moved"]:
        delta = now["y"] - y # up is more
        if abs(delta) > 0.002:
            say(("volume " if now["edge"] == "left" else "brightness ") + f"{delta:.4f}")
    elif now["edge"] == "top":
        if not now["skipped"] and abs(x - now["x0"]) > SWIPE:
            say("track next" if x > now["x0"] else "track prev")
            now["skipped"] = True # one for each swipe
    elif now["edge"] == "bottom":
        steps = int((x - now["x0"]) / STEP)
        if steps != now["steps"]:
            say(f"switch {steps - now['steps']}")
            now["steps"] = steps
    now["x"], now["y"] = x, y


def finish(now, lifted):
    hold(False)
    if now.get("edge") == "bottom":
        if now["started"]:
            say("switch end")
    elif now.get("edge") in ("left", "top") and lifted and not now["moved"] and time.monotonic() - now["begun"] < TAP:
        say("mute" if now["edge"] == "left" else "track toggle")


if __name__ == "__main__":
    main()
