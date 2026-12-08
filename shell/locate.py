#!/usr/bin/env python3
"""Where this computer is, from the system's location service (GeoClue), for the weather's "Precise" choice.

    locate.py           ask once and let go of the service again
    locate.py --watch   stay on it, with a line for every new place

Prints {latitude, longitude, accuracy, name} or {error} as JSON lines. The position is rounded to about a
kilometre before it leaves this program; the name is asked of OpenStreetMap with that rounded position. The
service is asked directly, so the desktop's location switch, which is for sandboxed applications, stays as it is.
"""
import ctypes
import json
import os
import signal
import subprocess
import sys
import time
import urllib.parse
import urllib.request

GEOCLUE = "org.freedesktop.GeoClue2"
# GeoClue only answers a user's applications while a permission agent runs; where the desktop has none, its own.
AGENTS = ("/usr/lib/geoclue-2.0/demos/agent", "/usr/libexec/geoclue-2.0/demos/agent")
WAIT = 20  # seconds for something better than the rough place from the internet address
ROUGH = 5000  # metres


def say(**line):
    print(json.dumps(line), flush=True)


def tied():
    """End with whatever started this."""
    ctypes.CDLL(None).prctl(1, signal.SIGTERM)


def agent():
    running = subprocess.run(["pgrep", "-u", str(os.getuid()), "-f", r"geoclue-2\.0/.*agent"], capture_output=True)
    program = next((path for path in AGENTS if os.access(path, os.X_OK)), None)
    if running.returncode == 0 or not program:
        return None
    return subprocess.Popen([program], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, preexec_fn=tied)


def name(latitude, longitude):
    query = urllib.parse.urlencode({"format": "jsonv2", "zoom": 14, "lat": latitude, "lon": longitude})
    request = urllib.request.Request("https://nominatim.openstreetmap.org/reverse?" + query, headers={"User-Agent": "hazel-shell"})
    try:
        with urllib.request.urlopen(request, timeout=10) as reply:
            address = json.load(reply).get("address", {})
    except (OSError, ValueError):
        return "Your location"
    district = address.get("city_district") or address.get("borough") or address.get("suburb")
    city = address.get("city") or address.get("town") or address.get("village") or address.get("county")
    return ", ".join(part for part in (district, city) if part) or "Your location"


def follow(watch):
    from gi.repository import Gio, GLib

    bus = Gio.bus_get_sync(Gio.BusType.SYSTEM)

    def call(path, interface, method, arguments=None):
        return bus.call_sync(GEOCLUE, path, interface, method, arguments, None, Gio.DBusCallFlags.NONE, 25000, None)

    def read(path, item):
        return call(path, "org.freedesktop.DBus.Properties", "Get", GLib.Variant("(ss)", (GEOCLUE + ".Location", item)))[0]

    loop = GLib.MainLoop()
    best, said, waiting = None, None, True

    def tell():
        nonlocal said
        if not best:
            say(error="The location service found nothing.")
            return
        latitude, longitude = round(best[0], 2), round(best[1], 2)
        if (latitude, longitude) != said:
            said = (latitude, longitude)
            say(latitude=latitude, longitude=longitude, accuracy=best[2], name=name(latitude, longitude))

    def moved(*arguments):
        nonlocal best
        path = arguments[5][1]
        place = (read(path, "Latitude"), read(path, "Longitude"), read(path, "Accuracy"))
        # While waiting the most exact one counts; later each good one is where the computer is now.
        if best is None or place[2] <= best[2] or (not waiting and place[2] <= ROUGH):
            best = place
        if place[2] <= 1000 or not waiting:
            tell()
            if not watch:
                loop.quit()

    def enough():
        nonlocal waiting
        waiting = False
        tell()
        if not watch:
            loop.quit()
        return False

    client = call("/org/freedesktop/GeoClue2/Manager", GEOCLUE + ".Manager", "GetClient")[0]
    for item, value in (("DesktopId", GLib.Variant("s", "hazel-shell")), ("RequestedAccuracyLevel", GLib.Variant("u", 8))):
        call(client, "org.freedesktop.DBus.Properties", "Set", GLib.Variant("(ssv)", (GEOCLUE + ".Client", item, value)))
    bus.signal_subscribe(GEOCLUE, GEOCLUE + ".Client", "LocationUpdated", client, None, Gio.DBusSignalFlags.NONE, moved)
    call(client, GEOCLUE + ".Client", "Start")
    GLib.timeout_add_seconds(WAIT, enough)
    try:
        from gi.repository import GLibUnix
        add_signal = GLibUnix.signal_add
    except (ImportError, AttributeError):  # older PyGObject
        add_signal = GLib.unix_signal_add
    for number in (signal.SIGTERM, signal.SIGINT):
        add_signal(GLib.PRIORITY_HIGH, number, loop.quit)
    try:
        loop.run()
    finally:
        call(client, GEOCLUE + ".Client", "Stop")


if __name__ == "__main__":
    if sys.argv[1:] not in ([], ["--watch"]):
        sys.exit(__doc__)
    tied()
    helper = None
    try:
        helper = agent()
        if helper:
            time.sleep(1)  # for it to introduce itself
        follow(bool(sys.argv[1:]))
    except ImportError:
        say(error="This needs the python-gobject package.")
    except Exception as error:  # GeoClue missing or refusing
        text = str(error)
        print("location:", text, file=sys.stderr)
        say(error="This needs the geoclue package." if "ServiceUnknown" in text
            else "The location service refused." if "AccessDenied" in text else "The location service did not answer.")
    finally:
        if helper:
            helper.terminate()
            helper.wait()
