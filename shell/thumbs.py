#!/usr/bin/env python3
"""Small copies of the wallpaper folder's pictures, so that the picker need not decode the originals.

    thumbs.py FOLDER   prints JSON lines: first {"files": […], "thumbs": {file: thumbnail}} with those already
                       made, then {"file", "thumb"} for each new one

Made once with vipsthumbnail, ImageMagick or Pillow and kept in ~/.cache/hazel/thumbs; without any of them, or
for a picture they cannot read, the picture stands for itself.
"""
import contextlib
import hashlib
import json
import os
import shutil
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor, as_completed

WIDTH, HEIGHT = 480, 300
KINDS = (".jpg", ".jpeg", ".png", ".webp")


def pictures(folder):
    """The pictures in the folder and in the folders directly in it."""
    found = []
    for root, folders, files in os.walk(folder, followlinks=True):
        if root != folder:
            folders.clear()
        found += [os.path.join(root, name) for name in files if name.lower().endswith(KINDS)]
    return sorted(found)


def named(cache, path):
    try:
        about = os.stat(path)
    except OSError:
        return None
    key = f"{path}\0{about.st_mtime_ns}\0{about.st_size}".encode(errors="surrogateescape")
    return f"{cache}/{hashlib.sha256(key).hexdigest()[:32]}.jpg"


def maker():
    """A function that makes one thumbnail, or None with nothing to make them with."""
    if shutil.which("vipsthumbnail"):
        return lambda source, target: subprocess.run(
            ["vipsthumbnail", source, "--size", f"{WIDTH}x{HEIGHT}", "--smartcrop", "centre", "-o", target + "[Q=85]"],
            capture_output=True, timeout=60).returncode == 0
    if shutil.which("magick"):
        return lambda source, target: subprocess.run(
            ["magick", source + "[0]", "-auto-orient", "-thumbnail", f"{WIDTH}x{HEIGHT}^", "-gravity", "center",
             "-extent", f"{WIDTH}x{HEIGHT}", "-quality", "85", target], capture_output=True, timeout=60).returncode == 0
    try:
        from PIL import Image, ImageOps
    except ImportError:
        return None

    def pillow(source, target):
        with Image.open(source) as picture:
            ImageOps.fit(ImageOps.exif_transpose(picture).convert("RGB"), (WIDTH, HEIGHT)).save(target, quality=85)
        return True
    return pillow


def say(**line):
    print(json.dumps(line), flush=True)


def main(folder):
    cache = (os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")) + "/hazel/thumbs"
    os.makedirs(cache, mode=0o700, exist_ok=True)
    # Only what is really there: a link to nothing has no name to give.
    targets = {path: target for path in pictures(folder) if (target := named(cache, path))}
    files = list(targets)
    make = maker()
    ready = {path: target if make else path for path, target in targets.items() if not make or os.path.exists(target)}
    say(files=files, thumbs=ready)

    def work(path):
        # Under another name until it is whole.
        part = f"{targets[path][:-4]}.{os.getpid()}.part.jpg"  # two runs may be at work
        try:
            if make(path, part):
                os.replace(part, targets[path])
                return path, targets[path]
        except Exception:  # an unreadable picture must not stop the others
            pass
        return path, path

    os.nice(10)
    with ThreadPoolExecutor(max_workers=min(4, os.cpu_count() or 1)) as pool:
        for done in as_completed([pool.submit(work, path) for path in targets if path not in ready]):
            path, thumb = done.result()
            say(file=path, thumb=thumb)
    # What belongs to pictures that are gone or were changed. A folder that is not there may only be unmounted.
    if os.path.isdir(folder):
        kept = set(targets.values())
        for name in os.listdir(cache):
            with contextlib.suppress(OSError):
                # Another run's half-made one is left alone for as long as it could still be at it.
                if f"{cache}/{name}" not in kept and not (name.endswith(".part.jpg") and time.time() - os.path.getmtime(f"{cache}/{name}") < 120):
                    os.unlink(f"{cache}/{name}")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
