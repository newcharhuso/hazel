#!/usr/bin/env python3
"""Colour temperature and software dimming, separately for each monitor.

Speaks wlr-gamma-control to the compositor with nothing but the standard library. Reads one JSON object per
line from stdin: {"DP-1": {"temp": 4000, "dim": 1.0}, ...}; monitors left out, or at 6500 K and full
brightness, are given back untouched. Writes {"refused": [names]} when another program holds a monitor's
colours. The compositor restores everything when this process ends.
"""
import array
import json
import math
import os
import select
import socket
import struct
import sys
import time

MANAGER = "zwlr_gamma_control_manager_v1"
NEUTRAL = 6500


def white(kelvin):
    """The colour of white at this temperature, relative to white at 6500 K (Tanner Helland's fit)."""
    def raw(k):
        t = k / 100
        r = 255 if t <= 66 else 329.698727446 * (t - 60) ** -0.1332047592
        g = 99.4708025861 * math.log(t) - 161.1195681661 if t <= 66 else 288.1221695283 * (t - 60) ** -0.0755148492
        b = 255 if t >= 66 else 0 if t <= 19 else 138.5177312231 * math.log(t - 10) - 305.0447927307
        return [max(0.0, min(255.0, c)) for c in (r, g, b)]
    return [min(1.0, c / n) for c, n in zip(raw(kelvin), raw(NEUTRAL))]


def ramps(size, temp, dim):
    table = array.array("H")
    for channel in white(temp):
        table.extend(round(65535 * channel * dim * i / max(size - 1, 1)) for i in range(size))
    return table.tobytes()


class Wayland:
    def __init__(self):
        name = os.environ.get("WAYLAND_DISPLAY", "wayland-0")
        path = name if name.startswith("/") else os.path.join(os.environ["XDG_RUNTIME_DIR"], name)
        self.socket = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        self.socket.connect(path)
        self.buffer = b""
        self.next = 2
        self.handlers = {1: self.on_display}
        self.registry = self.new(self.on_registry)
        self.manager = None
        self.outputs = {}  # global number -> monitor
        self.wanted = {}
        self.refused = []
        self.send(1, 1, struct.pack("=I", self.registry))
        self.roundtrip()  # the globals
        if self.manager is None:
            sys.exit("the compositor offers no gamma control")
        self.roundtrip()  # the monitors' names

    def new(self, handler):
        number, self.next = self.next, self.next + 1
        self.handlers[number] = handler
        return number

    def send(self, target, opcode, payload=b"", fds=()):
        message = struct.pack("=II", target, (8 + len(payload)) << 16 | opcode) + payload
        if fds:
            socket.send_fds(self.socket, [message], list(fds))
        else:
            self.socket.sendall(message)

    def read(self):
        data = self.socket.recv(4096)
        if not data:
            sys.exit(0)
        self.buffer += data
        while len(self.buffer) >= 8:
            target, word = struct.unpack_from("=II", self.buffer)
            size = word >> 16
            if len(self.buffer) < size:
                break
            body, self.buffer = self.buffer[8:size], self.buffer[size:]
            handler = self.handlers.get(target)
            if handler:
                handler(word & 0xFFFF, body)

    def roundtrip(self):
        done = []
        callback = self.new(lambda opcode, body: done.append(True))
        self.send(1, 0, struct.pack("=I", callback))
        while not done:
            self.read()

    @staticmethod
    def string(body, at):
        length = struct.unpack_from("=I", body, at)[0]
        return body[at + 4:at + 3 + length].decode(), at + 4 + (length + 3 & ~3)

    @staticmethod
    def text(value):
        data = value.encode() + b"\0"
        return struct.pack("=I", len(data)) + data + b"\0" * (-len(data) % 4)

    def bind(self, name, interface, version, handler):
        number = self.new(handler)
        self.send(self.registry, 0, struct.pack("=I", name) + self.text(interface) + struct.pack("=II", version, number))
        return number

    def on_display(self, opcode, body):
        if opcode == 0:
            sys.exit("wayland: " + self.string(body, 8)[0])

    def on_registry(self, opcode, body):
        name = struct.unpack_from("=I", body)[0]
        if opcode == 1:
            gone = self.outputs.pop(name, None)
            if gone:
                self.release(gone)
            return
        interface, at = self.string(body, 4)
        version = struct.unpack_from("=I", body, at)[0]
        if interface == MANAGER:
            self.manager = self.bind(name, interface, 1, lambda *_: None)
        elif interface == "wl_output" and version >= 4:
            monitor = {"name": None, "control": None, "size": 0, "applied": None, "retry": 0.0}

            def event(opcode, body, monitor=monitor):
                if opcode == 4:
                    monitor["name"] = self.string(body, 0)[0]

            monitor["object"] = self.bind(name, interface, 4, event)
            self.outputs[name] = monitor

    def release(self, monitor):
        if monitor["control"]:
            self.send(monitor["control"], 1)
            self.handlers.pop(monitor["control"], None)
        monitor.update(control=None, size=0, applied=None)

    def take(self, monitor):
        def event(opcode, body):
            if opcode == 0:
                monitor["size"] = struct.unpack_from("=I", body)[0]
            else:  # failed: someone else has it, or the monitor cannot do this
                self.release(monitor)
                monitor["retry"] = time.monotonic() + 5

        monitor["control"] = self.new(event)
        self.send(self.manager, 0, struct.pack("=II", monitor["control"], monitor["object"]))

    def apply(self):
        for monitor in list(self.outputs.values()):
            wish = self.wanted.get(monitor["name"])
            if not wish:
                self.release(monitor)
                monitor["retry"] = 0.0
            elif not monitor["control"]:
                if time.monotonic() >= monitor["retry"]:
                    self.take(monitor)
            elif monitor["size"] and monitor["applied"] != wish:
                table = os.memfd_create("gamma")
                os.write(table, ramps(monitor["size"], *wish))
                os.lseek(table, 0, os.SEEK_SET)
                self.send(monitor["control"], 0, fds=[table])
                os.close(table)
                monitor["applied"] = wish
        refused = sorted(m["name"] for m in self.outputs.values() if m["retry"] and m["name"] in self.wanted
                         and not m["applied"])
        if refused != self.refused:
            self.refused = refused
            print(json.dumps({"refused": refused}), flush=True)

    def want(self, line):
        wanted = {}
        for name, value in json.loads(line).items():
            temp = max(1500, min(NEUTRAL, int(value.get("temp", NEUTRAL))))
            dim = max(0.1, min(1.0, float(value.get("dim", 1.0))))
            if temp != NEUTRAL or dim != 1.0:
                wanted[name] = (temp, dim)
        self.wanted = wanted

    def run(self):
        pending = b""
        while True:
            self.apply()
            ready = select.select([self.socket, 0], [], [], 1.0)[0]
            if self.socket in ready:
                self.read()
            if 0 in ready:
                data = os.read(0, 4096)
                if not data:
                    return
                *lines, pending = (pending + data).split(b"\n")
                if lines:
                    try:
                        self.want(lines[-1])
                    except (ValueError, AttributeError, TypeError) as error:
                        print(f"bad request: {error}", file=sys.stderr, flush=True)


if __name__ == "__main__":
    Wayland().run()
