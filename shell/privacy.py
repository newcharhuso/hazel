"""Prints one JSON line whenever the set of programs using the microphone, a camera or screen capture changes."""
import ctypes, json, os, select, signal, socket, struct, subprocess, time

RECORDERS = {"wf-recorder", "wl-screenrec", "gpu-screen-recorder", "gpu-screen-reco"}


def run(*argv):
    try:
        return json.loads(subprocess.run(argv, capture_output=True, timeout=5, env={**os.environ, "LC_ALL": "C.UTF-8"}).stdout)
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return []


def microphone():
    streams = run("pactl", "-f", "json", "list", "source-outputs")
    if not streams:
        return set()
    # Listening to a monitor is listening to what plays, not to the room (visualisers, level meters).
    monitors = {s["index"] for s in run("pactl", "-f", "json", "list", "sources") if s.get("monitor_source")}
    users = set()
    for s in streams:
        p = s.get("properties", {})
        # The sound server's own plumbing (loopbacks, remapped sources) is passive; programs using it show themselves.
        if (s.get("source") in monitors or p.get("media.name") == "Peak detect" or p.get("stream.monitor") == "true"
                or p.get("node.passive") == "true"):
            continue
        users.add(p.get("application.name") or p.get("node.name") or "An application")
    return users


def video():
    """Camera and screen-share streams running in PipeWire, named after the program receiving them."""
    objects = run("pw-dump")
    nodes = {o["id"]: o.get("info", {}) for o in objects if o.get("type") == "PipeWire:Interface:Node"}
    feeds = {}
    for o in objects:
        if o.get("type") == "PipeWire:Interface:Link":
            info = o.get("info", {})
            feeds[info.get("input-node-id")] = info.get("output-node-id")

    def is_screen(info):
        name = info.get("props", {}).get("node.name", "").lower()
        return "xdph" in name or "xdg-desktop-portal" in name or "screen" in name

    camera, screen, shared, taken = set(), set(), set(), set()
    for number, info in nodes.items():
        p = info.get("props", {})
        if info.get("state") != "running":
            continue
        kind = p.get("media.class", "")
        if kind == "Video/Source" and is_screen(info):
            shared.add(number)
        elif kind == "Stream/Input/Video":
            who = p.get("application.name") or p.get("node.name") or "An application"
            source = feeds.get(number)
            if source in nodes and is_screen(nodes[source]):
                screen.add(who)
                taken.add(source)
            else:
                camera.add(who)
    if shared - taken:
        screen.add("A screen share (receiver unknown)")
    return camera, screen


def processes():
    """Programs that open a camera device themselves, and known screen recorders."""
    camera, screen = set(), set()
    for pid in filter(str.isdigit, os.listdir("/proc")):
        try:
            with open(f"/proc/{pid}/comm") as f:
                comm = f.read().strip()
            if comm in RECORDERS:
                screen.add(comm)
            if comm in ("pipewire", "wireplumber"):
                continue
            fds = f"/proc/{pid}/fd"
            if any(os.readlink(f"{fds}/{fd}").startswith("/dev/video") for fd in os.listdir(fds)):
                camera.add(comm)
        except OSError:
            continue
    return camera, screen


def recorders():
    """Which known screen recorders run. Some capture without a word to anyone, and this is cheap to ask."""
    found = set()
    for pid in filter(str.isdigit, os.listdir("/proc")):
        try:
            with open(f"/proc/{pid}/comm") as f:
                comm = f.read().strip()
        except OSError:
            continue
        if comm in RECORDERS:
            found.add(comm)
    return found


def sound_events():
    """The sound server telling of recordings that start, change or end."""
    try:
        libc = ctypes.CDLL(None)
        return subprocess.Popen(["pactl", "subscribe"], stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
                                env={**os.environ, "LC_ALL": "C.UTF-8"},
                                preexec_fn=lambda: libc.prctl(1, signal.SIGTERM))  # ends when we do, however that is
    except OSError:
        return None


def screen_events():
    """Hyprland's event socket, which announces screen capture. None under another compositor."""
    signature = os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
    if not signature:
        return None
    link = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    try:
        link.connect(f"{os.environ.get('XDG_RUNTIME_DIR', '')}/hypr/{signature}/.socket2.sock")
    except OSError:
        link.close()
        return None
    return link


class Cameras:
    """Tells when a camera device is opened or closed, or one appears."""
    OPEN, CLOSE, CREATE, DELETE = 0x20, 0x08 | 0x10, 0x100, 0x200

    def __init__(self):
        self.libc = ctypes.CDLL(None, use_errno=True)
        self.number = self.libc.inotify_init1(os.O_CLOEXEC | os.O_NONBLOCK)
        self.devices = None
        if self.number >= 0:
            self.devices = self.add("/dev", self.CREATE | self.DELETE)
            for name in os.listdir("/dev"):
                if name.startswith("video"):
                    self.add("/dev/" + name, self.OPEN | self.CLOSE)

    def add(self, path, mask):
        return self.libc.inotify_add_watch(self.number, path.encode(), mask)

    def read(self):
        """Whether what arrived concerns a camera."""
        data, at, matters = os.read(self.number, 8192), 0, False
        while at + 16 <= len(data):
            watch, mask, _, length = struct.unpack_from("iIII", data, at)
            name = data[at + 16:at + 16 + length].rstrip(b"\0").decode(errors="replace")
            at += 16 + length
            if watch != self.devices:
                matters = True
            elif name.startswith("video"):
                matters = True
                if mask & self.CREATE:
                    self.add("/dev/" + name, self.OPEN | self.CLOSE)
        return matters


def scan():
    camera, screen = video()
    more_camera, more_screen = processes()
    camera |= more_camera
    screen |= more_screen
    if screen:
        camera -= {"xdg-desktop-por"}
    return {"mic": sorted(microphone()), "camera": sorted(camera), "screen": sorted(screen)}


def main():
    """Looks when something happens. A slow look now and then covers what no event announces; a faster one
    runs while something is in use, or where a source of events is missing."""
    last, parent = None, os.getppid()
    cameras, sound, screen = Cameras(), None, None
    due, again, retry = 0.0, None, 0.0
    pending, running, glance = {}, set(), 0.0
    while os.getppid() == parent:  # ends with the shell that started it, even if that was killed
        now = time.monotonic()
        if now >= retry and (sound is None or screen is None):
            sound, screen, retry = sound or sound_events(), screen or screen_events(), now + 30
        if now >= glance:
            glance, seen = now + 4, recorders()
            if seen != running:
                running, due = seen, now
        if now >= due or (again is not None and now >= again):
            if again is not None and now >= again:
                again = None
            state = scan()
            if state != last:
                print(json.dumps(state), flush=True)
                last = state
            complete = sound is not None and screen is not None and cameras.devices is not None
            due = time.monotonic() + (3 if not complete else 5 if any(state.values()) else 45)
        sources = {}
        if sound:
            sources[sound.stdout.fileno()] = "sound"
        if screen:
            sources[screen.fileno()] = "screen"
        if cameras.number >= 0:
            sources[cameras.number] = "camera"
        wait = max(0.0, min(due, again or due) - time.monotonic())
        for ready in select.select(list(sources), [], [], min(wait, 2.0))[0]:
            kind = sources[ready]
            if kind == "camera":
                changed = cameras.read()
            else:
                data = os.read(ready, 65536)
                if not data:
                    if kind == "sound":
                        sound.wait()
                        sound = None
                    else:
                        screen.close()
                        screen = None
                    pending.pop(kind, None)
                    due, retry = 0.0, time.monotonic() + 5
                    continue
                *lines, pending[kind] = (pending.get(kind, b"") + data).split(b"\n")
                if kind == "sound":
                    # "on source" covers recordings too; the looks themselves only add clients, which are ignored.
                    changed = any(b" on source" in line for line in lines)
                else:
                    changed = any(line.startswith(b"screencast") for line in lines)
            if changed:
                # Soon, once things have settled, and once more for streams that are slow to start running.
                soon = time.monotonic() + 0.4
                due = min(due, soon) if due > soon else due
                again = time.monotonic() + 2.5


if __name__ == "__main__":
    main()
