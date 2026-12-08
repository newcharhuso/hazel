#!/usr/bin/env python3
"""The application shortcuts on the desktop, as JSON, for the launcher: installed applications are known to the
shell already, these are not. Only executable files count, the usual sign that a shortcut is meant to be run."""
import json
import locale
import os
import re
import shutil


def folder():
    home = os.path.expanduser("~")
    path = home + "/Desktop"
    try:
        config = os.environ.get("XDG_CONFIG_HOME") or home + "/.config"
        with open(config + "/user-dirs.dirs", encoding="utf-8") as dirs:
            for line in dirs:
                found = re.match(r'\s*XDG_DESKTOP_DIR="(.*)"', line)
                if found:
                    path = found[1].replace("$HOME", home)
    except OSError:
        pass
    # Set to the home folder itself, there is no desktop.
    return None if os.path.realpath(path) == os.path.realpath(home) else path


def read(path):
    """The keys of the [Desktop Entry] group."""
    keys, inside = {}, False
    with open(path, encoding="utf-8", errors="replace") as file:
        for line in file.read(65536).splitlines():
            if line.startswith("["):
                inside = line.strip() == "[Desktop Entry]"
            elif inside and "=" in line and not line.startswith("#"):
                key, value = line.split("=", 1)
                keys.setdefault(key.strip(), value.strip())
    return keys


def local(keys, key):
    language = (locale.setlocale(locale.LC_MESSAGES) or "").split(".")[0].split("@")[0]
    for name in (language, language.split("_")[0]):
        if f"{key}[{name}]" in keys:
            return keys[f"{key}[{name}]"]
    return keys.get(key, "")


def entries(path):
    for name in sorted(os.listdir(path)):
        file = os.path.join(path, name)
        if not name.endswith(".desktop") or not os.path.isfile(file) or not os.access(file, os.X_OK):
            continue
        try:
            keys = read(file)
        except OSError:
            continue
        if keys.get("Type") != "Application" or not keys.get("Exec") or not keys.get("Name"):
            continue
        if "true" in (keys.get("Hidden"), keys.get("NoDisplay")) or (keys.get("TryExec") and not shutil.which(keys["TryExec"])):
            continue
        yield {
            "id": name[: -len(".desktop")], "file": file, "name": local(keys, "Name"),
            "genericName": local(keys, "GenericName"), "comment": local(keys, "Comment"),
            "keywords": [k for k in local(keys, "Keywords").split(";") if k],
            "icon": keys.get("Icon", ""), "startupClass": keys.get("StartupWMClass", ""), "execString": keys["Exec"],
        }


if __name__ == "__main__":
    try:
        locale.setlocale(locale.LC_MESSAGES, "")
    except locale.Error:
        pass
    path = folder()
    print(json.dumps(list(entries(path)) if path and os.path.isdir(path) else []))
