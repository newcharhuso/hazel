#!/usr/bin/env python3
"""Settings of Nothing and CMF earphones, for menus/Earbuds.qml.

    earbuds.py ADDRESS NAME [once]

Prints the device's state as one JSON object per line; takes commands as JSON lines on stdin, [what, value...].
Nothing here assumes a change worked: after the device acknowledges one, the value is read back from it.

The protocol is Nothing's own, over Bluetooth RFCOMM. Its numbers and layouts were learnt from two community
projects, ear (web) and Something X; the code is Hazel's own.
"""
import errno
import json
import os
import select
import socket
import struct
import sys
import time

# ── Models ───────────────────────────────────────────────────────────────────
# anc: which noise settings exist (bits: 1 high, 2 mid, 4 low, 8 adaptive, 16 transparency, 32 off).
# codec: 2 LHDC, 4 LDAC. spatial: 1 head tracked, 2 fixed, 8 concert, 16 theatre, 32 game.
# bass: number of bass levels. eq: "presets", or "modes" (CMF and others' "listening modes").
BUDS = dict(anc=0, codec=0, spatial=0, bass=0, eq="presets", advanced=False, dual=True, fit=False, latency=True,
            wear=True, shape="buds", extra=())


def model(name, **more):
    return dict(BUDS, name=name, **more)


MODELS = {
    "B181": model("Ear (1)", anc=53, dual=False, latency=False, extra=("led",), ring="one"),
    "B157": model("Ear (stick)", anc=0, dual=False, advanced=True),
    "B155": model("Ear (2)", anc=63, codec=2, advanced=True, fit=True, extra=("personal_anc", "personal_sound")),
    "B171": model("Ear", anc=63, codec=6, bass=5, advanced=True, fit=True, extra=("personal_sound",)),
    "B162": model("Ear (a)", anc=63, codec=4, bass=5, fit=True),
    "B174": model("Ear (open)", advanced=True, wear=False),
    "B173": model("Ear (3)", anc=63, codec=4, bass=5, spatial=6, advanced=True, fit=True,
                  extra=("super_mic", "call_transparency", "walkie_talkie")),
    "B190": model("Ear (3a)", anc=63, codec=4, spatial=6, advanced=True, fit=True),
    "B163": model("CMF Buds Pro", anc=55, dual=False),
    "B164": model("CMF Neckband Pro", anc=63, bass=5, spatial=6, wear=False, shape="one"),
    "B168": model("CMF Buds", anc=49, bass=5, eq="modes"),
    "B172": model("CMF Buds Pro 2", anc=63, codec=4, bass=5, spatial=6, eq="modes", fit=True),
    "B195": model("CMF Buds Pro 2", anc=63, codec=4, bass=3, spatial=6, eq="modes", fit=True),
    "B179": model("CMF Buds 2", anc=63, bass=5, spatial=6, eq="modes", fit=True),
    "B197": model("CMF Buds 2", anc=63, bass=3, spatial=6, eq="modes", fit=True),
    "B184": model("CMF Buds 2 Plus", anc=63, codec=4, bass=5, spatial=6, eq="modes", fit=True),
    "B185": model("CMF Buds 2a", anc=49, bass=5, eq="modes", wear=False),
    "B189": model("CMF Clip Pro", codec=4, bass=3, spatial=6, eq="modes", wear=False,
                  extra=("long_power", "leak_guard")),
    "B170": model("Headphone (1)", anc=63, codec=4, bass=5, spatial=7, advanced=True, shape="one"),
    "B186": model("Headphone (a)", anc=63, codec=4, bass=3, spatial=28, advanced=True, wear=False, shape="one"),
    "B192": model("Headphone (1) Pro", anc=63, codec=4, spatial=7, advanced=True, shape="one"),
    "B175": model("CMF Headphone Pro", anc=63, codec=4, spatial=28, eq="modes", wear=False, shape="one"),
}
# Bluetooth names, the most particular first.
NAMES = [("headphone (1) pro", "B192"), ("headphone (1)", "B170"), ("headphone (a)", "B186"), ("headphone pro", "B175"),
         ("clip pro", "B189"), ("neckband pro", "B164"), ("buds pro 2", "B172"), ("buds 2 plus", "B184"),
         ("buds 2a", "B185"), ("buds 2", "B179"), ("buds pro", "B163"), ("cmf buds", "B168"), ("ear (3a)", "B190"),
         ("ear (3)", "B173"), ("ear (open)", "B174"), ("ear (a)", "B162"), ("ear (2)", "B155"), ("ear (1)", "B181"),
         ("ear (stick)", "B157"), ("nothing ear", "B171")]


def model_of(name):
    low = name.lower()
    return next((base for part, base in NAMES if part in low), None)


# ── What the earphones can be asked ──────────────────────────────────────────

NOISE = [("off", "Off", 5, 32), ("transparency", "Transparency", 7, 16), ("low", "Low", 3, 4), ("mid", "Mid", 2, 2),
         ("high", "High", 1, 1), ("adaptive", "Adaptive", 4, 8)]
EQ = [(0, "Balanced"), (3, "More bass"), (2, "More treble"), (1, "Voice"), (5, "Custom")]
EQ_MODES = list(enumerate(["Balanced", "Rock", "Electronic", "Pop", "Vocals", "Classical", "Custom"]))
SPATIAL = [("Off", 0, 0, 0), ("Head tracked", 1, 1, 1), ("Fixed", 2, 1, 0), ("Concert", 8, 2, 0),
           ("Theatre", 16, 3, 0), ("Game", 32, 4, 0)]
CODECS = [(0, "AAC", 0), (1, "LHDC", 2), (2, "LDAC", 4)]
GESTURES = {1: "Press", 2: "Double", 3: "Triple", 7: "Hold", 9: "Double and hold", 11: "Both buds"}
ACTIONS = {1: "Nothing", 2: "Play / pause", 8: "Skip back", 9: "Skip forward", 10: "Noise: all three",
           20: "Noise: cancel / off", 21: "Noise: transparency / off", 22: "Noise: transparency / cancel",
           11: "Voice assistant", 18: "Volume up", 19: "Volume down", 24: "Camera shutter", 27: "Spatial audio",
           29: "Mic on / off", 31: "News", 32: "Channel hop", 33: "Essential Space", 34: "EQ preset",
           35: "Bass tuning", 36: "Treble tuning", 37: "Voice recording"}
CYCLES = [10, 20, 21, 22]


def choices(base, kind, common):
    """The actions one gesture of one model can be given."""
    media = [8, 9, 11]
    hold = CYCLES + [18, 19, 11]
    if MODELS[base]["shape"] == "one" and base != "B164":
        if kind == 1 and common == 5:  # the bass / treble slider
            return [35, 36]
        if common == 1:  # the roller
            return CYCLES if base == "B175" else CYCLES + [1]
        return {"B170": [32, 11, 31] + CYCLES + [27, 33, 29, 34, 1], "B186": [32, 11, 31] + CYCLES + [24, 33, 29, 34, 1],
                "B192": [11, 31] + CYCLES + [24, 29, 1], "B175": [31, 11] + CYCLES + [27, 33, 29, 1]}[base]
    if base == "B164":
        return CYCLES if kind == 7 else media
    if base == "B181":
        return [10, 1] if kind == 7 else media + [1]
    if kind == 11:
        return [37, 1]
    if base in ("B162", "B179", "B197", "B184", "B185"):  # the Ear (a) family
        return {2: media, 3: media, 7: CYCLES + [18, 19, 11], 9: hold + [1]}.get(kind, [])
    if base in ("B163", "B168", "B172", "B195"):  # tap, not pinch
        return {2: [2] + media + [1], 3: media + [1], 7: CYCLES + [11, 1], 9: [18, 19, 11, 1]}.get(kind, [])
    if base == "B157":
        return {2: media, 3: media, 7: [18, 19, 11, 10], 9: [1, 18, 19, 11, 10]}.get(kind, [])
    if base == "B174":
        return {2: media, 3: media, 7: [18, 19, 11], 9: [18, 19, 11, 1]}.get(kind, [])
    if base == "B189":
        return {2: media + [1], 3: media + [1], 7: [18, 19, 11, 1], 9: [18, 19, 11, 1]}.get(kind, [])
    if base == "B190":
        return {2: [9, 8, 11, 31], 3: [9, 8, 11, 31, 1], 7: CYCLES + [18, 19, 37, 11, 31, 29, 1],
                9: CYCLES + [18, 19, 37, 11, 31, 1]}.get(kind, [])
    if base == "B173":
        return {2: media, 3: media + [1], 7: hold + [29, 1], 9: hold + [1]}.get(kind, [])
    return {2: media, 3: media, 7: hold, 9: hold + [1]}.get(kind, [])


# ── Frames ───────────────────────────────────────────────────────────────────

def crc(data):
    value = 0xFFFF
    for byte in data:
        value ^= byte
        for _ in range(8):
            value = (value >> 1) ^ 0xA001 if value & 1 else value >> 1
    return value


def frame(command, payload, number):
    head = struct.pack("<BHHHB", 0x55, 0x0160, command, len(payload), number) + bytes(payload)
    return head + struct.pack("<H", crc(head))


def frames(buffer):
    """Whole frames at the start of `buffer` as (command, payload), and what is left of it."""
    found = []
    while True:
        start = buffer.find(0x55)
        if start < 0:
            return found, b""
        buffer = buffer[start:]
        if len(buffer) < 8:
            return found, buffer
        _, control, command, length, _ = struct.unpack_from("<BHHHB", buffer)
        total = 8 + length + (2 if control & 0x20 else 0)
        if length > 1024:  # not a frame: that 0x55 was inside something else
            buffer = buffer[1:]
            continue
        if len(buffer) < total:
            return found, buffer
        if not control & 0x20 or struct.unpack_from("<H", buffer, 8 + length)[0] == crc(buffer[:8 + length]):
            found.append((command, buffer[8:8 + length]))
        buffer = buffer[total:]


# The firmware's floats are byte-reversed big-endian ones, which is plain little-endian but for the zero quirk.
def number(value):
    return struct.pack("<f", value)


def read_number(raw):
    return struct.unpack("<f", raw)[0]


# ── State ────────────────────────────────────────────────────────────────────

# name: (request, payload). The answer comes back with bit 15 cleared.
READS = {
    "battery": (0xC007, []), "noise": (0xC01E, [3]), "eq": (0xC01F, []), "mode": (0xC050, []), "custom": (0xC044, []),
    "bass": (0xC04E, []), "advanced": (0xC04C, []), "bands": (0xC04D, [255]), "spatial": (0xC04F, []),
    "codec": (0xC029, []), "dual": (0xC027, []), "devices": (0xC028, [0]), "wear": (0xC00E, []), "latency": (0xC041, []),
    "gestures": (0xC018, []), "firmware": (0xC042, []), "serial": (0xC006, []), "personal_anc": (0xC020, []),
    "personal_sound": (0xC022, []), "super_mic": (0xC05E, []), "call_transparency": (0xC05F, []),
    "walkie_talkie": (0xC060, []), "long_power": (0xC067, []), "leak_guard": (0xC071, []), "led": (0xC017, []),
}
SWITCHES = {"personal_anc": 0xF011, "personal_sound": 0xF015, "super_mic": 0xF05F, "call_transparency": 0xF060,
            "walkie_talkie": 0xF061, "long_power": 0xF068, "leak_guard": 0xF075}
PUSHES = {0xE001: "battery", 0xE003: "noise", 0xE00D: "fit"}


def wanted(base):
    spec = MODELS[base]
    reads = ["battery", "firmware", "serial", "gestures", "mode" if spec["eq"] == "modes" else "eq", "custom"]
    if spec["anc"]:
        reads.append("noise")
    for key, has in (("bass", spec["bass"]), ("advanced", spec["advanced"]), ("bands", spec["advanced"]),
                     ("spatial", spec["spatial"]), ("codec", spec["codec"]), ("dual", spec["dual"]),
                     ("devices", spec["dual"]), ("wear", spec["wear"]), ("latency", spec["latency"])):
        if has:
            reads.append(key)
    return reads + list(spec["extra"])


def parse(name, data, state, base):
    """Puts one answer into the state. Short or odd answers change nothing."""
    spec = MODELS[base]
    if name == "battery" and data:
        state["battery"] = [{"part": {2: "Left", 3: "Right", 4: "Case", 6: "Battery"}.get(data[i], "?"),
                             "percent": data[i + 1] & 0x7F, "charging": bool(data[i + 1] & 0x80)}
                            for i in range(1, min(len(data) - 1, 1 + data[0] * 2), 2)]
    elif name == "noise":
        for i in range(0, len(data) - 1, 3):
            if data[i] == 1:
                state["noise"] = next((key for key, _, wire, _ in NOISE if wire == data[i + 1]),
                                      "off" if data[i + 1] == 0 else "transparency" if data[i + 1] == 0xFE else "high")
            elif data[i] == 2 and 1 <= data[i + 1] <= 4:
                state["strength"] = next(key for key, _, wire, _ in NOISE if wire == data[i + 1])
    elif name in ("eq", "mode") and data:
        state["eq"] = data[0]
    elif name == "custom" and len(data) >= 45:
        mid, treble, bass = (read_number(data[6 + i * 13:10 + i * 13]) for i in range(3))
        state["custom"] = [round(bass), round(mid), round(treble)]
        state["custom_raw"] = data.hex()
    elif name == "bass" and len(data) >= 2:
        level = [0, 5, 10].index(data[1]) if spec["bass"] == 3 and data[1] in (0, 5, 10) else data[1] // 2
        state["bass"] = {"on": data[0] == 1, "level": level}
    elif name == "advanced" and data:
        state["advanced"] = data[0] == 1
    elif name == "bands" and len(data) >= 6 and len(data) >= 6 + data[1] * 13:
        state["bands"] = [{"gain": round(read_number(data[7 + i * 13:11 + i * 13])),
                           "frequency": round(read_number(data[11 + i * 13:15 + i * 13]))} for i in range(data[1])]
        state["bands_raw"] = data.hex()
    elif name == "spatial" and data:
        head = data[1] if len(data) > 1 else 0
        state["spatial"] = next((label for label, _, mode, tracked in SPATIAL
                                 if tracked == head and (head or mode == data[0])), "Off")
    elif name == "codec" and data:
        state["codec"] = data[0]
    elif name in ("dual", "latency", *SWITCHES) and data:
        state[name] = data[0] == 1
    elif name == "wear" and len(data) >= 3:
        state["wear"] = data[2] == 1
    elif name == "devices" and len(data) >= 3:
        found, at = [], 3
        for _ in range(data[2]):
            if at + 8 > len(data):
                break
            length = data[at + 7] & 0x7F
            found.append({"address": ":".join("%02X" % b for b in data[at + 1:at + 7]),
                          "name": data[at + 8:at + 8 + length].decode(errors="replace"),
                          "connected": bool(data[at] & 0x0F), "here": bool(data[at] & 0xF0)})
            at += 8 + length
        state["devices"] = found
    elif name == "gestures" and data:
        sides = {2: "Left", 3: "Right", 6: ""}
        rows = []
        for i in range(data[0]):
            entry = data[1 + i * 4:5 + i * 4]
            if len(entry) < 4:
                break
            device, common, kind, action = entry
            options = choices(base, kind, common)
            if device not in sides or kind not in GESTURES or not options:
                continue
            label = GESTURES[kind]
            if spec["shape"] == "one" and base != "B164":
                label = {1: {10: "Button press", 5: "Slider"}, 7: {10: "Button hold", 1: "Roller hold"}}.get(kind, {}).get(common, label)
            rows.append({"side": sides[device], "key": [device, common, kind], "label": label, "action": action,
                         "value": ACTIONS.get(action, "Action %d" % action),
                         "options": [{"action": a, "label": ACTIONS[a]} for a in options]})
        state["gestures"] = rows
    elif name == "firmware":
        state["firmware"] = data.decode(errors="replace").strip("\0 \r\n")
    elif name == "serial":
        for line in data.decode(errors="replace").splitlines():
            parts = line.strip("\0").split(",", 2)
            if len(parts) == 3 and parts[1] == "4":
                state["serial"] = parts[2].strip()
    elif name == "fit" and len(data) >= 2:
        verdict = {0: "seals well", 1: "try another tip or adjust"}
        if 2 in data[:2]:
            state["fit"] = "Put both earbuds in your ears and run it again"
        else:
            state["fit"] = "Left %s · Right %s" % (verdict.get(data[0], "no result"), verdict.get(data[1], "no result"))
    elif name == "led" and data:
        state["led"] = ["#%02x%02x%02x" % tuple(data[2 + i * 4:5 + i * 4]) for i in range(data[0]) if 4 + i * 4 < len(data)]


def command(what, args, state, base):
    """A change asked by the menu, as (request, payload, names to read back)."""
    spec = MODELS[base]
    if what == "noise":
        wire = next(w for key, _, w, bit in NOISE if key == args[0] and spec["anc"] & bit)
        return 0xF00F, [1, wire, 0], ["noise"]
    if what == "eq":
        if spec["eq"] == "modes":
            return 0xF01D, [int(args[0]), 0], ["mode", "custom"]
        return 0xF010, [int(args[0]), 0], ["eq", "custom", "advanced"]
    if what == "custom":  # bass, mid, treble, each -6 to 6
        data = bytearray.fromhex(state["custom_raw"])
        bass, mid, treble = (max(-6, min(6, int(v))) for v in args[0])
        data[1:5] = number(-max(0, bass, mid, treble))
        for i, gain in enumerate((mid, treble, bass)):
            data[6 + i * 13:10 + i * 13] = number(gain)
        return 0xF041, data, ["custom"]
    if what == "bass":
        on, level = bool(args[0]), max(1, min(spec["bass"], int(args[1]) or 1))
        return 0xF051, [int(on), [0, 5, 10][level - 1] if spec["bass"] == 3 else level * 2], ["bass"]
    if what == "advanced":
        return 0xF04F, [int(bool(args[0])), 0], ["advanced", "eq"]
    if what == "band":  # index, gain: every band is sent, with the frequencies and widths the device had
        data = bytearray.fromhex(state["bands_raw"])
        index, gain = int(args[0]), max(-6, min(6, int(args[1])))
        if not 0 <= index < data[1]:
            raise ValueError("no such band")
        data[7 + index * 13:11 + index * 13] = number(gain)
        data[2:6] = number(-max([0] + [read_number(data[7 + i * 13:11 + i * 13]) for i in range(data[1])]))
        data[0] = 0
        return 0xF050, data[:6 + data[1] * 13], ["bands"]
    if what == "spatial":
        _, _, mode, head = next(s for s in SPATIAL if s[0] == args[0])
        return 0xF052, [mode, head], ["spatial", "bass", "advanced"]
    if what == "codec":
        return 0xF01C, [int(args[0])], ["codec"]
    if what == "dual":
        return 0xF01A, [int(bool(args[0]))], ["dual", "devices"]
    if what == "connect":  # address, on
        return 0xF01B, [int(bool(args[1]))] + [int(b, 16) for b in args[0].split(":")], ["devices"]
    if what == "wear":
        return 0xF004, [1, 1, int(bool(args[0]))], ["wear"]
    if what == "latency":
        return 0xF040, [1 if args[0] else 2, 0], ["latency"]
    if what == "gesture":  # [device, common, kind], action
        device, common, kind = (int(v) for v in args[0])
        if int(args[1]) not in choices(base, kind, common):
            raise ValueError("this gesture cannot do that")
        return 0xF003, [1, device, common, kind, int(args[1])], ["gestures"]
    if what == "ring":  # part ("Left", "Right" or ""), on
        on = int(bool(args[1]))
        if spec.get("ring") == "one":
            return 0xF002, [on], []
        if spec["shape"] == "one":
            return 0xF002, [6, on], []
        return 0xF002, [2 if args[0] == "Left" else 3, on], []
    if what == "fit":
        return 0xF014, [1], []
    if what == "led":  # one colour for all five
        colour = bytes.fromhex(args[0].lstrip("#"))
        if len(colour) != 3:
            raise ValueError("not a colour")
        return 0xF00D, [5] + [b for i in range(1, 6) for b in (i, *colour)], ["led"]
    if what in SWITCHES:
        return SWITCHES[what], [int(bool(args[0]))], [what]
    raise ValueError("unknown command")


def public(state, base):
    spec = MODELS[base]
    out = {k: v for k, v in state.items() if not k.endswith("_raw")}
    out.update(model=spec["name"], shape=spec["shape"], bassLevels=spec["bass"], fitTest=spec["fit"],
               noiseChoices=[{"key": k, "label": l} for k, l, _, bit in NOISE if spec["anc"] & bit],
               eqChoices=[{"value": v, "label": l} for v, l in (EQ_MODES if spec["eq"] == "modes" else EQ)],
               customValue=6 if spec["eq"] == "modes" else 5,
               spatialChoices=[l for l, bit, _, _ in SPATIAL if not bit or spec["spatial"] & bit],
               codecChoices=[{"value": v, "label": l} for v, l, bit in CODECS if not bit or spec["codec"] & bit])
    return out


# ── The session ──────────────────────────────────────────────────────────────

class Session:
    def __init__(self, sock, base, emit):
        self.sock, self.base, self.emit = sock, base, emit
        self.state, self.buffer, self.sequence, self.shown = {}, b"", 0, None
        self.error, self.awaited = "", None  # awaited: (address, connected or not, give up at)

    def send(self, request, payload=()):
        self.sequence = self.sequence % 255 + 1
        self.sock.sendall(frame(request, payload, self.sequence))

    def receive(self):
        data = self.sock.recv(1024)
        if not data:
            raise ConnectionError("the earphones hung up")
        found, self.buffer = frames(self.buffer + data)
        return found

    def take(self, command_id, payload):
        name = PUSHES.get(command_id) or next((n for n, (req, _) in READS.items() if command_id == req & 0x7FFF), None)
        if name:
            parse(name, payload, self.state, self.base)

    def ask(self, request, payload=(), wait=1.0):
        """Sends and waits for its answer, taking in whatever else arrives. True if the answer came."""
        self.send(request, payload)
        end = time.monotonic() + wait
        while (left := end - time.monotonic()) > 0:
            if not select.select([self.sock], [], [], left)[0]:
                break
            answered = False
            for command_id, data in self.receive():
                self.take(command_id, data)
                answered = answered or command_id == request & 0x7FFF
            if answered:
                return True
        return False

    def read(self, names):
        """Asks for them all at once: one after another, each answer's wait adds up to a second or more."""
        waiting = {READS[name][0] & 0x7FFF for name in names}
        for name in names:
            self.send(*READS[name])
        end = time.monotonic() + 1.2
        while waiting and (left := end - time.monotonic()) > 0:
            if not select.select([self.sock], [], [], left)[0]:
                break
            for command_id, data in self.receive():
                self.take(command_id, data)
                waiting.discard(command_id)

    def show(self):
        out = public(self.state, self.base)
        out["error"] = self.error
        if out != self.shown:
            self.shown = out
            self.emit(out)

    def settle(self):
        """The other devices connect and leave in their own time: a request stands until the list shows it."""
        if not self.awaited:
            return
        address, wanted, until = self.awaited
        now = next((d["connected"] for d in self.state.get("devices", []) if d["address"] == address), False)
        if now != wanted and time.monotonic() < until:
            return
        if now != wanted:
            self.error = "The earphones could not %s that device" % ("connect to" if wanted else "disconnect")
        self.awaited = None
        self.state.pop("pending", None)

    def change(self, what, args):
        self.error = ""
        try:
            request, payload, again = command(what, args, self.state, self.base)
        except (KeyError, ValueError, StopIteration, IndexError, TypeError):
            self.error = "That setting is not available"
            self.shown = None
            return self.show()
        if what == "connect":
            self.awaited = (args[0], bool(args[1]), time.monotonic() + 20)
            self.state["pending"] = args[0]
            self.show()  # "connecting" at once
        if not self.ask(request, payload, wait=3.0) and what != "connect":
            self.error = "The earphones did not accept that"
        self.read(again)
        self.settle()
        self.shown = None  # the menu hears back even when nothing changed
        self.show()

    def start(self):
        self.ask(0xC001, wait=2.0)  # the official app's greeting, without which some ignore changes
        self.ask(0xF001)
        self.read(wanted(self.base))
        self.show()  # once, whole: the menu does not grow piece by piece

    def run(self, commands):
        """Reads everything, then takes changes until `commands` closes. None: only the reading."""
        self.start()
        if commands is None:
            return
        polled, listed, typed = time.monotonic(), time.monotonic(), b""
        while True:
            ready = select.select([self.sock, commands], [], [], 1)[0]
            moved = False
            if self.sock in ready:
                for command_id, data in self.receive():
                    self.take(command_id, data)
                    moved = moved or command_id == 0xE00E  # a device came or went
                self.show()
            if commands in ready:
                data = os.read(commands, 4096)  # unbuffered, so that no line waits behind select()
                if not data:
                    return
                *lines, typed = (typed + data).split(b"\n")
                for line in lines:
                    try:
                        what, *args = json.loads(line)
                    except (ValueError, TypeError):
                        continue
                    self.change(what, args)
            now = time.monotonic()
            # Every second while a device is awaited, else now and then: the phone can take or leave them too.
            if "devices" in self.state and (moved or now - listed >= (1 if self.awaited else 5)):
                listed = now
                self.read(["devices"])
                self.settle()
                self.show()
            if now - polled > 20:
                polled = now
                self.read(["battery"])
                self.show()


def connect(address):
    """The channel that speaks the protocol. Which one that is differs between models."""
    free = time.monotonic() + 2.5
    for channel in [15, 17, 16, 18, 14, 13, 12, 11, 10, 9, 8, 7, 6, 5, 4, 3, 2, 1]:
        while True:
            sock = socket.socket(socket.AF_BLUETOOTH, socket.SOCK_STREAM, socket.BTPROTO_RFCOMM)
            sock.settimeout(4)
            try:
                sock.connect((address, channel))
                sock.sendall(frame(0xC001, [], 1))
                if select.select([sock], [], [], 1.2)[0] and sock.recv(64)[:1] == b"\x55":
                    sock.settimeout(5)
                    return sock
            except OSError as error:
                # Busy: the menu that was just closed has not let go yet.
                if error.errno == errno.EBUSY and time.monotonic() < free:
                    sock.close()
                    time.sleep(0.2)
                    continue
            sock.close()
            break
    return None


def main():
    address, name = sys.argv[1], sys.argv[2]

    def emit(value):
        print(json.dumps(value), flush=True)

    base = model_of(name)
    if not base:
        return emit({"error": "This model is not known yet", "gone": True})
    try:
        sock = connect(address)
        if not sock:
            return emit({"error": "The earphones did not answer. Another app may be using their settings", "gone": True})
        Session(sock, base, emit).run(None if "once" in sys.argv[3:] else sys.stdin.fileno())
    except (OSError, ConnectionError):
        emit({"error": "Lost the connection to the earphones", "gone": True})


if __name__ == "__main__":
    main()
