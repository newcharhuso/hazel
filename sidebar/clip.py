#!/usr/bin/env python3
"""Clipboard history with images: store (run by wl-paste --watch) | list | copy ID | delete ID | clear."""
import fcntl, hashlib, json, os, subprocess, sys, time

ROOT = os.path.join(os.environ.get("XDG_STATE_HOME") or os.path.expanduser("~/.local/state"), "hazel-clipboard")
ITEMS, INDEX = os.path.join(ROOT, "items"), os.path.join(ROOT, "index.json")
KEEP, LIMIT = 100, 20 * 1024 * 1024
IMAGES = {"image/png": "png", "image/jpeg": "jpg", "image/webp": "webp", "image/gif": "gif", "image/bmp": "bmp"}


def paste(*args):
    return subprocess.run(["wl-paste", *args], capture_output=True, timeout=10).stdout


def load():
    try:
        with open(INDEX, encoding="utf-8") as f:
            entries = json.load(f)
    except (OSError, ValueError):
        return []
    # Files are found by name in today's folder, so a moved history keeps working; entries without one go.
    for e in entries:
        e["file"] = os.path.join(ITEMS, os.path.basename(e["file"]))
    return [e for e in entries if os.path.exists(e["file"])]


def save(entries):
    with open(INDEX + ".new", "w", encoding="utf-8") as f:
        json.dump(entries, f)
    os.replace(INDEX + ".new", INDEX)
    wanted = {e["file"] for e in entries}
    for name in os.listdir(ITEMS):
        if os.path.join(ITEMS, name) not in wanted:
            os.remove(os.path.join(ITEMS, name))


def read_selection():
    # Password managers mark secrets; those are never written down.
    if os.environ.get("CLIPBOARD_STATE") in ("sensitive", "nil", "clear"):
        return None
    types = paste("--list-types").decode(errors="replace").split()
    if "x-kde-passwordManagerHint" in types:
        return None
    text = any(t.startswith("text/plain") or t in ("UTF8_STRING", "STRING", "TEXT") for t in types)
    image = next((m for m in IMAGES if m in types), None)
    if image and not text:
        return "image", image, paste("--type", image)
    if text or any(t.startswith("text/") for t in types):
        data = paste("--no-newline", "--type", "text")
        return ("text", "text/plain;charset=utf-8", data) if data.strip() else None
    return None


def store():
    found = read_selection()
    if not found:
        return
    kind, mime, data = found
    if not data or len(data) > LIMIT:
        return
    ident = hashlib.sha256(data).hexdigest()[:20]
    path = os.path.join(ITEMS, ident + "." + (IMAGES.get(mime) or "txt"))
    with open(path, "wb") as f:
        f.write(data)
    preview = " ".join(data[:2000].decode(errors="replace").split())[:200] if kind == "text" else ""
    entry = {"id": ident, "kind": kind, "mime": mime, "file": path, "size": len(data), "preview": preview, "at": int(time.time())}
    save([entry] + [e for e in load() if e["id"] != ident][: KEEP - 1])


def main():
    os.umask(0o077)
    os.makedirs(ITEMS, mode=0o700, exist_ok=True)
    command = sys.argv[1] if len(sys.argv) > 1 else "list"
    if command == "store":
        sys.stdin.buffer.read()  # the watcher pipes the data in; the best type is fetched below instead
    with open(os.path.join(ROOT, "lock"), "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        if command == "store":
            store()
        elif command == "list":
            print(json.dumps(load()))
        elif command == "copy":
            for e in load():
                if e["id"] == sys.argv[2]:
                    fcntl.flock(lock, fcntl.LOCK_UN)
                    with open(e["file"], "rb") as f:
                        subprocess.run(["wl-copy", "--type", e["mime"]], stdin=f, stdout=subprocess.DEVNULL,
                                       stderr=subprocess.DEVNULL, check=True)
        elif command == "delete":
            save([e for e in load() if e["id"] != sys.argv[2]])
        elif command == "clear":
            save([])


main()
