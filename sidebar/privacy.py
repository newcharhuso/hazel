"""Prints one JSON line whenever the set of programs using the microphone, a camera or screen capture changes."""
import json, os, subprocess, time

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


def main():
    last, parent = None, os.getppid()
    while os.getppid() == parent:  # ends with the shell that started it, even if that was killed
        camera, screen = video()
        more_camera, more_screen = processes()
        camera |= more_camera
        screen |= more_screen
        if screen:
            camera -= {"xdg-desktop-por"}
        state = {"mic": sorted(microphone()), "camera": sorted(camera), "screen": sorted(screen)}
        if state != last:
            print(json.dumps(state), flush=True)
            last = state
        time.sleep(3)


if __name__ == "__main__":
    main()
