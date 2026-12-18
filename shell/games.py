#!/usr/bin/env python3
"""What Steam and Heroic are downloading, read from the files they keep, for the download list.

    games.py   prints {"steam": [...], "heroic": [...], "heroicDone": [...], "running": {"steam", "heroic"}}

Nothing here talks to either program or changes a file of theirs. Steam keeps a manifest per game, with the bytes
fetched so far. Heroic keeps its queue and what finished; how far the download has got is only in the log its
downloader writes, which is read for that.
"""
import json
import os
import re
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
# Steam's app state flags (EAppState) that mean data is being moved.
PAUSED = 512
BUSY = 256 | 1024 | 262144 | 524288 | 1048576 | 2097152 | 4194304  # running, started, adding, allocating, downloading, staging, committing
QUEUED = 2
INSTALLED = 4


def running(*names):
    done = subprocess.run(["pgrep", "-x", "|".join(names)], capture_output=True)
    return done.returncode == 0


def field(text, name):
    found = re.search(r'^\s*"%s"\s+"([^"]*)"' % name, text, re.M)
    return found.group(1) if found else ""


def number(text, name):
    try:
        return int(field(text, name) or 0)
    except ValueError:
        return 0


def steam_libraries():
    """The steamapps folders of every library Steam knows."""
    roots = [HOME + "/.local/share/Steam", HOME + "/.steam/steam", HOME + "/.var/app/com.valvesoftware.Steam/.local/share/Steam"]
    found, seen = [], set()
    for root in roots:
        listing = root + "/steamapps/libraryfolders.vdf"
        more = []
        try:
            with open(listing, errors="replace") as file:
                more = re.findall(r'"path"\s+"([^"]+)"', file.read(1 << 20))
        except OSError:
            pass
        for path in [root] + more:
            folder = os.path.realpath(path + "/steamapps")
            if folder not in seen and os.path.isdir(folder):
                seen.add(folder)
                found.append(folder)
    return found


def steam():
    games = []
    for folder in steam_libraries():
        try:
            names = [n for n in os.listdir(folder) if n.startswith("appmanifest_") and n.endswith(".acf")]
        except OSError:
            continue
        for name in names:
            try:
                with open(f"{folder}/{name}", errors="replace") as file:
                    text = file.read(1 << 16)
            except OSError:
                continue
            flags = number(text, "StateFlags")
            fetch, fetched = number(text, "BytesToDownload"), number(text, "BytesDownloaded")
            stage, staged = number(text, "BytesToStage"), number(text, "BytesStaged")
            # Fetching first, then putting the files in place.
            done, total = (fetched, fetch) if fetch and fetched < fetch else (staged, stage) if stage else (0, 0)
            games.append({
                "id": "steam:" + field(text, "appid"), "name": field(text, "name") or "App " + field(text, "appid"),
                "flags": flags, "done": done, "total": total, "installing": bool(fetch and fetched >= fetch and stage),
                "size": number(text, "SizeOnDisk"), "path": f"{folder}/common/{field(text, 'installdir')}",
                "waiting": fetch > fetched,
                "folder": folder,
            })
    busy = any(g["flags"] & BUSY and not g["flags"] & PAUSED for g in games)
    for game in games:
        flags = game["flags"]
        # A queued update is only told apart from one that is simply available while something is downloading.
        game["state"] = ("paused" if flags & PAUSED else "downloading" if flags & BUSY else
                         "queued" if flags & QUEUED and busy and game.pop("waiting") else
                         "installed" if flags & INSTALLED else "other")
        game.pop("waiting", None)
        # Steam saves its progress in the manifest only when a download is paused, so while it runs the partial
        # files are the live figure (it counts a little extra: files being put in place).
        if game["state"] == "downloading" and not game["installing"] and game["total"]:
            live = allocated(f"{game.pop('folder')}/downloading/{game['id'][6:]}", time.monotonic() + 1.5)
            if live:
                game["done"] = min(game["total"], max(game["done"], live))
                game["live"] = True
        game.pop("folder", None)
    return games


def heroic_file():
    for base in (os.environ.get("XDG_CONFIG_HOME") or HOME + "/.config", HOME + "/.var/app/com.heroicgameslauncher.hgl/config"):
        path = base + "/heroic/store/download-manager.json"
        if os.path.exists(path):
            return path
    return None


def allocated(folder, until):
    """Bytes in use under a folder, None if it takes too long."""
    total = 0
    stack = [folder]
    while stack:
        if time.monotonic() > until:
            return None
        try:
            with os.scandir(stack.pop()) as entries:
                for entry in entries:
                    if entry.is_dir(follow_symlinks=False):
                        stack.append(entry.path)
                    elif entry.is_file(follow_symlinks=False):
                        total += entry.stat(follow_symlinks=False).st_blocks * 512
        except OSError:
            pass
    return total


def downloading(app):
    """Whether one of Heroic's downloaders is at work on this game. They are scripts, so it is their command line that
    names them (python3 ./legendary install ID), not the process."""
    done = subprocess.run(["pgrep", "-f", r"(legendary|gogdl|nile)( .*)? %s( |$)" % re.escape(app)], capture_output=True)
    return done.returncode == 0


def heroic_log(app, runner):
    """The newest log of a game's installs and updates, or None."""
    for base in (os.environ.get("XDG_STATE_HOME") or HOME + "/.local/state", HOME + "/.var/app/com.heroicgameslauncher.hgl/.local/state"):
        folder = f"{base}/Heroic/logs/games/{app}_{runner}"
        try:
            logs = [f"{folder}/{n}" for n in os.listdir(folder) if n.endswith(".log")]
        except OSError:
            continue
        if logs:
            return max(logs, key=os.path.getmtime)
    return None


def progress(path, size, since):
    """What the downloader last wrote: {"done", "total", "speed", "eta"}, or None. `since` is when this download
    started, so that an older log is not taken for it."""
    try:
        changed = os.path.getmtime(path)
        if changed < since - 5:
            return None
        with open(path, "rb") as file:
            head = file.read(1 << 13).decode(errors="replace")
            file.seek(max(0, os.path.getsize(path) - (1 << 13)))
            tail = file.read().decode(errors="replace")
    except OSError:
        return None

    def last(pattern, text):
        found = re.findall(pattern, text)
        return found[-1] if found else None

    percent = last(r"Progress: ([0-9]+(?:\.[0-9]+)?)", tail)
    if percent is None:
        return None
    # After a resume legendary counts only what is left, and says at the start how much was there already.
    mib = 1 << 20
    left = last(r"Install size: ([0-9.]+) MiB", head)
    there = last(r"([0-9.]+) MiB \(unchanged / skipped\)", head)
    total = (float(left) + float(there or 0)) * mib if left else size
    done = (float(there or 0) * mib if left else 0) + float(percent) / 100 * (float(left) * mib if left else size)
    out = {"done": int(done), "total": int(total), "speed": 0, "eta": 0}
    if time.time() - changed < 15:  # an old line says nothing about now
        rate = last(r"\+ Download\s*- ([0-9.]+) MiB/s", tail)
        eta = last(r"ETA: (\d+):(\d\d):(\d\d)", tail)
        out["speed"] = int(float(rate or 0) * mib)
        out["eta"] = int(eta[0]) * 3600 + int(eta[1]) * 60 + int(eta[2]) if eta else 0
    return out


def heroic(alive):
    path = heroic_file()
    if not path or not alive:
        return [], []
    try:
        with open(path) as file:
            store = json.load(file)
    except (OSError, ValueError):
        return [], []
    queue = []

    def entry(item):
        params = item["params"] if isinstance(item.get("params"), dict) else json.loads(item["params"])
        info = params.get("gameInfo") or {}
        install = (info.get("install") or {}).get("install_path") or ""
        folder = next((p for p in (install, os.path.join(params.get("path") or "", info.get("folder_name") or "-")) if p and os.path.isdir(p)), "")
        return params, info, folder

    for index, item in enumerate(store.get("queue", [])):
        try:
            params, info, folder = entry(item)
            app, size = params["appName"], int(params.get("sizeBytes") or 0)
            started = (item.get("startTime") or 0) / 1000
            at_work = downloading(app)
            # The first in line that was started and has no downloader has been paused.
            state = "downloading" if at_work else "paused" if index == 0 and started else "queued"
            log = heroic_log(app, params.get("runner", "")) if started else None
            queue.append({"id": "heroic:" + app, "name": info.get("title") or app, "total": size, "state": state,
                          "kind": item.get("type", ""), "path": folder, "progress": progress(log, size, started) if log else None})
        except (KeyError, TypeError, ValueError):
            continue
    finished = []
    for item in store.get("finished", [])[-12:]:
        try:
            params, info, folder = entry(item)
            if item.get("status") == "done":
                finished.append({"id": "heroic:" + params["appName"], "name": info.get("title") or params["appName"],
                                 "size": int(params.get("sizeBytes") or 0), "path": folder,
                                 "ended": int(item.get("endTime") or 0)})
        except (KeyError, TypeError, ValueError):
            continue
    return queue, finished


def main():
    alive = {"steam": running("steam"), "heroic": running("heroic")}
    games = steam() if alive["steam"] else []
    queue, finished = heroic(alive["heroic"])
    print(json.dumps({"steam": games, "heroic": queue, "heroicDone": finished, "running": alive}))
    return 0


if __name__ == "__main__":
    sys.exit(main())
