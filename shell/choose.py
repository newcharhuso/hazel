"""Asking the user for files.

    choose.py            exit code 0 if there is a way to ask

The desktop's file chooser portal (org.freedesktop.portal.FileChooser) opens whatever the user has set as their
chooser, so that is asked first. zenity or kdialog are only for a system without the portal.
"""
import os
import secrets
import shutil
import subprocess
import sys

BUS = "org.freedesktop.portal.Desktop"
OBJECT = "/org/freedesktop/portal/desktop"
CHOOSER = "org.freedesktop.portal.FileChooser"


def connect():
    """(Gio, GLib, session bus) if the portal's file chooser is there, else None."""
    try:
        import gi
        gi.require_version("Gio", "2.0")
        from gi.repository import Gio, GLib
        bus = Gio.bus_get_sync(Gio.BusType.SESSION)
        bus.call_sync(BUS, OBJECT, "org.freedesktop.DBus.Properties", "Get", GLib.Variant("(ss)", (CHOOSER, "version")),
                      None, Gio.DBusCallFlags.NONE, 10000, None)
    except Exception:  # no PyGObject, no session bus or no portal
        return None
    return Gio, GLib, bus


def portal(Gio, GLib, bus, title, filters, multiple):
    token = "hazel" + secrets.token_hex(8)
    sender = bus.get_unique_name()[1:].replace(".", "_")
    loop = GLib.MainLoop()
    answer = []

    def responded(_bus, _sender, _path, _interface, _signal, values):
        code, results = values.unpack()
        if code == 0:
            answer.extend(Gio.File.new_for_uri(uri).get_path() for uri in results.get("uris", []))
        loop.quit()

    def listen(path):
        return bus.signal_subscribe(BUS, "org.freedesktop.portal.Request", "Response", path, None, Gio.DBusSignalFlags.NONE, responded)

    expected = f"{OBJECT}/request/{sender}/{token}"
    listen(expected)  # before asking, so that a quick answer is not missed
    # A portal that goes away must not leave the caller waiting for ever.
    bus.signal_subscribe("org.freedesktop.DBus", "org.freedesktop.DBus", "NameOwnerChanged", "/org/freedesktop/DBus", BUS,
                         Gio.DBusSignalFlags.NONE, lambda *_: loop.quit())
    options = {"handle_token": GLib.Variant("s", token), "multiple": GLib.Variant("b", multiple)}
    if filters:
        listed = [(label, [(0, glob) for pattern in patterns.split() for glob in (pattern, pattern.upper())])
                  for label, patterns in filters]
        options["filters"] = GLib.Variant("a(sa(us))", listed)
        options["current_filter"] = GLib.Variant("(sa(us))", listed[0])
    handle = bus.call_sync(BUS, OBJECT, CHOOSER, "OpenFile", GLib.Variant("(ssa{sv})", ("", title, options)),
                           GLib.VariantType("(o)"), Gio.DBusCallFlags.NONE, 30000, None).unpack()[0]
    if handle != expected:
        listen(handle)
    loop.run()
    return [path for path in answer if path]


def program(filters, multiple):
    if shutil.which("zenity"):
        argv = ["zenity", "--file-selection"]
        if multiple:
            argv += ["--multiple", "--separator=\n"]
        argv += [f"--file-filter={label} | {patterns} {patterns.upper()}" for label, patterns in filters]
        if filters:
            argv.append("--file-filter=All files | *")
    elif shutil.which("kdialog"):
        argv = ["kdialog", "--getopenfilename", os.path.expanduser("~")]
        argv += ["\n".join(f"{patterns}|{label}" for label, patterns in filters)] if filters else []
        if multiple:
            argv += ["--multiple", "--separate-output"]
    else:
        return None
    done = subprocess.run(argv, capture_output=True, text=True)
    return [line for line in done.stdout.splitlines() if line] if done.returncode == 0 else []


def files(title, filters=(), multiple=False):
    """The chosen paths, [] if the user thought better of it, None without any file chooser.

    `filters` are (label, "*.a *.b") pairs."""
    found = connect()
    if found:
        try:
            return portal(*found, title, filters, multiple)
        except Exception:  # a portal without a working chooser behind it
            pass
    return program(filters, multiple)


def available():
    return bool(connect() or shutil.which("zenity") or shutil.which("kdialog"))


if __name__ == "__main__":
    sys.exit(0 if available() else 1)
