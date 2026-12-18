#!/usr/bin/env python3
"""What the Phone menu needs from KDE Connect beyond what kdeconnect-cli says.

    phone.py                          every reachable device, as JSON
    phone.py battery                  the first reachable phone's charge, for the sidebar
    phone.py tell MESSAGE             put it on the reachable phones; fails if none is
    phone.py send ID                  pick files and send them
    phone.py browse ID                open the phone's storage in the file manager
    phone.py dismiss ID NOTIFICATION  clear a notification on the phone
    phone.py reply ID REPLY TEXT      answer a message from its notification
"""
import html
import json
import os
import re
import socket
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
import choose  # noqa: E402

SERVICE = "org.kde.kdeconnect"
DEVICE = "org.kde.kdeconnect.device"


def run(*argv, timeout=10):
    return subprocess.run(argv, capture_output=True, text=True, timeout=timeout)


def path(device, *parts):
    return "/".join(("/modules/kdeconnect/devices", device) + parts)


def call(where, interface, method, *args):
    done = run("busctl", "--user", "--json=short", "call", SERVICE, where, interface, method, *args)
    if done.returncode:
        raise OSError(done.stderr.strip())
    return json.loads(done.stdout)["data"] if done.stdout.strip() else []


def properties(where, interface):
    try:
        return {key: value["data"] for key, value in call(where, "org.freedesktop.DBus.Properties", "GetAll", "s", interface)[0].items()}
    except (OSError, ValueError, KeyError, IndexError):
        return {}


# The markup KDE Connect puts around a conversation: senders in bold, messages parted by line breaks.
TAG = re.compile(r"</?(?:b|i|u|s|em|strong|br|p|a|img|span|font|tt)(?:\s[^<>]*)?/?>", re.I)


def plain(text):
    """A notification's text without markup. Text that carries none is left exactly as written."""
    if not TAG.search(text):
        return text
    text = re.sub(r"<(?:br|/p)\s*/?>", "\n", text, flags=re.I)
    text = re.sub(r"<(b|strong)>(.*?)</\1>:?[ \t]*", r"\2: ", text, flags=re.I)
    text = html.unescape(TAG.sub("", text))
    return "\n".join(line.strip() for line in text.split("\n") if line.strip())


def answering(listing, number):
    """False if the phone's address, over the local network, does not answer. KDE Connect keeps calling a phone
    reachable for a while after it left the network, and that must not show as a phone there to use. A phone
    that is not on a LAN link, or whose address is not known, is taken as it is.

    A locked phone saves power on Wi-Fi and can take several seconds to answer, so it is waited for."""
    found = re.search(r"%s on (\d+\.\d+\.\d+\.\d+) via LAN" % re.escape(number), listing)
    if not found:
        return True
    try:
        socket.create_connection((found.group(1), 1716), timeout=8).close()
    except ConnectionRefusedError:
        pass # nothing listening, but the phone is there to say so
    except OSError:
        return False
    return True


def devices():
    found = []
    listing = run("kdeconnect-cli", "-l").stdout
    for line in run("kdeconnect-cli", "-a", "--id-name-only").stdout.splitlines():
        number, _, name = line.partition(" ")
        if not name or not answering(listing, number):
            continue
        try:
            plugins = [p.removeprefix("kdeconnect_") for p in call(path(number), DEVICE, "loadedPlugins")[0]]
        except (OSError, ValueError, IndexError):
            plugins = []
        battery = properties(path(number, "battery"), DEVICE + ".battery") if "battery" in plugins else {}
        signal = properties(path(number, "connectivity_report"), DEVICE + ".connectivity_report") if "connectivity_report" in plugins else {}
        found.append({
            "id": number, "name": name, "plugins": plugins,
            "battery": battery.get("charge", -1), "charging": battery.get("isCharging", False),
            "network": signal.get("cellularNetworkType", ""), "strength": signal.get("cellularNetworkStrength", -1),
            "notifications": notifications(number) if "notifications" in plugins else [],
        })
    return found


def notifications(device):
    try:
        numbers = call(path(device, "notifications"), DEVICE + ".notifications", "activeNotifications")[0]
    except (OSError, ValueError, IndexError):
        return []
    found = []
    for number in numbers[-12:][::-1]:
        p = properties(path(device, "notifications", number), DEVICE + ".notifications.notification")
        if p:
            found.append({"id": number, "app": p.get("appName", ""), "title": plain(p.get("title", "")),
                          "text": plain(p.get("text") or p.get("ticker", "")), "dismissable": p.get("dismissable", False),
                          "reply": p.get("replyId", "")})
    return found


def tell(message):
    run("notify-send", "-a", "Hazel", "Phone", message)


def battery():
    """{"charge": percent, "charging": bool} of the first reachable phone, {} if there is none or it reports none."""
    listing = run("kdeconnect-cli", "-l").stdout
    for line in run("kdeconnect-cli", "-a", "--id-name-only").stdout.splitlines():
        number, _, name = line.partition(" ")
        if not name or not answering(listing, number):
            continue
        found = properties(path(number, "battery"), DEVICE + ".battery")
        if found.get("charge", -1) >= 0:
            return {"charge": found["charge"], "charging": found.get("isCharging", False)}
    return {}


def ping(message):
    """Puts a message on every phone that can be reached now. False if there was none."""
    listing, sent = run("kdeconnect-cli", "-l").stdout, False
    for line in run("kdeconnect-cli", "-a", "--id-name-only").stdout.splitlines():
        number, _, name = line.partition(" ")
        if not name or not answering(listing, number):
            continue
        # Not a second computer that happens to be paired.
        if properties(path(number), DEVICE).get("type", "phone") in ("desktop", "laptop", "tv"):
            continue
        sent = run("kdeconnect-cli", "-d", number, "--ping-msg", message).returncode == 0 or sent
    return sent


def picked():
    """Files chosen in the user's file chooser."""
    return choose.files("Send to phone", multiple=True) or []


def main(args):
    if not args:
        print(json.dumps({"devices": devices(), "dialog": choose.available()}))
        return 0
    if args[0] == "battery":
        print(json.dumps(battery()))
        return 0
    if args[0] == "tell":
        return 0 if ping(args[1]) else 1
    action, device, *rest = args
    if action == "send":
        files = picked()
        failed = [f for f in files if run("kdeconnect-cli", "-d", device, "--share", f, timeout=60).returncode]
        if files:
            tell(f"{len(failed)} of {len(files)} files could not be sent" if failed else f"Sending {len(files)} file{'s' * (len(files) > 1)}")
        return bool(failed)
    if action == "browse":
        sftp = DEVICE + ".sftp"
        try:
            if call(path(device, "sftp"), sftp, "startBrowsing")[0]:
                return 0
            reason = call(path(device, "sftp"), sftp, "getMountError")[0]
        except (OSError, ValueError, IndexError) as error:
            reason = str(error)
        tell("The phone's storage could not be opened. " + reason)
        return 1
    if action == "dismiss":
        call(path(device, "notifications", rest[0]), DEVICE + ".notifications.notification", "dismiss")
    elif action == "reply":
        call(path(device, "notifications"), DEVICE + ".notifications", "sendReply", "ss", rest[0], rest[1])
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
