#!/usr/bin/env python3
"""Keeps a copy of the cover that is playing, for the lock screen, which makes no network requests.

    cover.py URL FOLDER   fetch the picture at an http(s) URL into FOLDER and name it in FOLDER/cover.json

Only the current cover is kept.
"""
import hashlib
import json
import os
import sys
import urllib.request

LIMIT = 5 * 1024 * 1024
KINDS = ((b"\xff\xd8\xff", ".jpg"), (b"\x89PNG\r\n\x1a\n", ".png"), (b"GIF8", ".gif"), (b"RIFF", ".webp"))


def write(path, data):
    with open(os.open(path + ".new", os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600), "wb") as f:
        f.write(data)
    os.replace(path + ".new", path)


def main(url, folder):
    if not url.lower().startswith(("http://", "https://")):
        return 2
    with urllib.request.urlopen(url, timeout=15) as response:
        data = response.read(LIMIT + 1)
    kind = next((ext for start, ext in KINDS if data.startswith(start)), None)
    if kind is None or len(data) > LIMIT:
        print("not a picture, or too large", file=sys.stderr)
        return 1
    os.makedirs(folder, mode=0o700, exist_ok=True)
    name = "cover-" + hashlib.sha256(url.encode()).hexdigest()[:24] + kind
    write(os.path.join(folder, name), data)
    write(os.path.join(folder, "cover.json"), json.dumps({"url": url, "file": os.path.join(folder, name)}).encode())
    for old in os.listdir(folder):
        if old.startswith("cover-") and old != name:
            os.remove(os.path.join(folder, old))
    return 0


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    sys.exit(main(sys.argv[1], sys.argv[2]))
