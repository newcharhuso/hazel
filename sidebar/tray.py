"""StatusNotifierItem bridge: tray.py list DIR | menu KEY | click KEY ID | activate KEY (exit 3: only has a menu)"""
import hashlib, json, os, re, struct, subprocess, sys, time, zlib
import dbus

bus = dbus.SessionBus()
PROPS, SNI, MENU = dbus.PROPERTIES_IFACE, "org.kde.StatusNotifierItem", "com.canonical.dbusmenu"

def split(key):
    i = key.find("/")
    return (key[:i], key[i:]) if i > 0 else (key, "/StatusNotifierItem")

def props(key):
    svc, path = split(key)
    return bus.get_object(svc, path).GetAll(SNI, dbus_interface=PROPS, timeout=2)

def png(pixmap, directory):
    w, h, argb = int(pixmap[0]), int(pixmap[1]), bytes(bytearray(pixmap[2]))
    path = os.path.join(directory, "tray-" + hashlib.sha1(argb).hexdigest()[:16] + ".png")
    if not os.path.exists(path):
        rows = b""
        for y in range(h):
            line = argb[y * w * 4:(y + 1) * w * 4]
            rows += b"\0" + b"".join(line[i + 1:i + 4] + line[i:i + 1] for i in range(0, len(line), 4))
        chunk = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
        os.makedirs(directory, exist_ok=True)
        with open(path, "wb") as f:
            f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0))
                    + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))
    return path

def themed(root, name):
    for base, _, files in os.walk(root):
        for ext in (".svg", ".png"):
            if name + ext in files:
                return os.path.join(base, name + ext)

def items(directory):
    watcher = bus.get_object("org.kde.StatusNotifierWatcher", "/StatusNotifierWatcher")
    out = []
    for key in watcher.Get("org.kde.StatusNotifierWatcher", "RegisteredStatusNotifierItems", dbus_interface=PROPS):
        try:
            p = props(str(key))
            if p.get("Status") == "Passive":
                continue
            name, root = str(p.get("IconName") or ""), str(p.get("IconThemePath") or "")
            icon = themed(root, name) if name and root else None
            if not icon and name:
                icon = name
            if not icon and p.get("IconPixmap"):
                icon = png(max(p["IconPixmap"], key=lambda x: int(x[0])), directory)
            tip = p.get("ToolTip")
            title = str(p.get("Title") or (tip[2] if tip else "") or p.get("Id") or "Tray item").split("_status_icon")[0]
            out.append({"key": str(key), "title": title, "id": str(p.get("Id") or ""), "icon": icon or ""})
        except dbus.DBusException:
            pass
    return out

def menu_object(key):
    svc, _ = split(key)
    return dbus.Interface(bus.get_object(svc, str(props(key)["Menu"])), MENU)

def menu(key):
    m = menu_object(key)
    try:
        m.AboutToShow(0)
    except dbus.DBusException:
        pass
    _, layout = m.GetLayout(0, -1, dbus.Array([], signature="s"))
    out = []
    def walk(node, depth):
        for child in node[2]:
            ident, p = int(child[0]), child[1]
            if not p.get("visible", True):
                continue
            label = str(p.get("label", "")).replace("__", "\0").replace("_", "").replace("\0", "_")
            out.append({"id": ident, "label": label, "depth": depth, "enabled": bool(p.get("enabled", True)),
                        "separator": p.get("type") == "separator", "checked": int(p.get("toggle-state", 0)) == 1,
                        "parent": len(child[2]) > 0})
            walk(child, depth + 1)
    walk(layout, 0)
    return out

def click(key, ident):
    menu_object(key).Event(ident, "clicked", dbus.Int32(0, variant_level=1), dbus.UInt32(int(time.time()) & 0xFFFFFFFF))

def parents(pid):
    while pid > 1:
        yield pid
        try:
            with open(f"/proc/{pid}/stat") as f:
                pid = int(f.read().rsplit(")", 1)[1].split()[1])
        except OSError:
            return

def focus_window(key):
    """Focus a window of the process that owns the tray item."""
    owner = int(bus.get_object("org.freedesktop.DBus", "/org/freedesktop/DBus").GetConnectionUnixProcessID(
        split(key)[0], dbus_interface="org.freedesktop.DBus"))
    clients = json.loads(subprocess.run(["hyprctl", "-j", "clients"], capture_output=True, timeout=3).stdout or b"[]")
    for client in sorted(clients, key=lambda c: c.get("focusHistoryID", 99)):
        if client.get("mapped") and owner in parents(client.get("pid", 0)):
            subprocess.run(["hyprctl", "dispatch", 'hl.dsp.focus({ window = "address:%s" })' % client["address"]],
                           capture_output=True, timeout=3)
            return True
    return False

def activate(key):
    """What a left click does: the item's own action, else its window, else its Show/Open entry."""
    svc, path = split(key)
    try:
        if not props(key).get("ItemIsMenu", False):
            bus.get_object(svc, path).Activate(0, 0, dbus_interface=SNI, timeout=2)
            return 0
    except dbus.DBusException:
        pass  # Ayatana indicators (Spotify and friends) have no activate action
    try:
        if focus_window(key):
            return 0
        for e in menu(key):
            if e["enabled"] and not e["separator"] and not e["parent"] and re.match(r"(show|open|restore)\b", e["label"], re.I):
                click(key, e["id"])
                return 0
    except (dbus.DBusException, OSError, ValueError, subprocess.SubprocessError):
        pass
    return 3

command = sys.argv[1]
if command == "list":
    print(json.dumps(items(sys.argv[2])))
elif command == "menu":
    print(json.dumps(menu(sys.argv[2])))
elif command == "click":
    click(sys.argv[2], int(sys.argv[3]))
elif command == "activate":
    sys.exit(activate(sys.argv[2]))
