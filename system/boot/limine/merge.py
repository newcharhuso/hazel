#!/usr/bin/env python3
"""merge.py LIMINE_CONF THEME_DIR  prints LIMINE_CONF with its look replaced by the Hazel theme in THEME_DIR.

Only global look options before the first menu entry are replaced. The theme's pictures are expected in
/hazel on the partition holding limine.conf, and get their BLAKE2B hashes, which Secure Boot asks for.
"""
import hashlib
import os
import re
import sys

LOOK = re.compile(r"\s*(term_\w+|interface_branding\w*|interface_help\w*|wallpaper\w*|backdrop)\s*:")
NOTE = re.compile(r"\s*#\s*(CachyOS Limine theme|Author: diegons490|Hazel theme)")


def merge(old, theme):
    lines = old.split("\n")
    first = next((i for i, line in enumerate(lines) if line.lstrip().startswith("/")), None)
    if first is None:
        raise SystemExit("no menu entry found: not a limine.conf this can edit")
    head = [line for line in lines[:first] if not (LOOK.match(line) or NOTE.match(line))]
    # the block goes before the first entry's own comment, if it has one
    at = next((i for i, line in enumerate(head) if line.startswith("comment:")), len(head))
    with open(os.path.join(theme, "hazel.conf"), encoding="utf-8") as f:
        block = f.read().strip().split("\n")
    for i, line in enumerate(block):
        found = re.match(r"(wallpaper|term_font): boot\(\):/hazel/(\S+)$", line)
        if found:
            with open(os.path.join(theme, found[2]), "rb") as f:
                block[i] += "#" + hashlib.blake2b(f.read()).hexdigest()
    before = "\n".join(head[:at]).rstrip("\n").split("\n")
    out = before + ["", "# Hazel theme"] + block + [""] + head[at:] + lines[first:]
    return re.sub(r"\n{3,}", "\n\n", "\n".join(out[: len(out) - len(lines) + first])) + "\n" + "\n".join(lines[first:])


if __name__ == "__main__":
    with open(sys.argv[1], encoding="utf-8") as f:
        sys.stdout.write(merge(f.read(), sys.argv[2]))
