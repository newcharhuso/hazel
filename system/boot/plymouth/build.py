#!/usr/bin/env python3
"""Hazel's boot splash and disk password screen for Plymouth.

    build.py OUT [--wallpaper PICTURE] [--size WIDTHxHEIGHT]

Writes the theme "hazel" into OUT: pictures drawn from the wallpaper and palette, and hazel.script.
Without --wallpaper the one chosen in Hazel is used. Needs python-pillow and fontconfig.
"""
import argparse
import importlib.util
import json
import os
import re
import shutil

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.realpath(__file__))
# the Limine theme already knows where the wallpaper, palette and font are
spec = importlib.util.spec_from_file_location("limine_theme", os.path.join(HERE, "..", "limine", "theme.py"))
shared = importlib.util.module_from_spec(spec)
spec.loader.exec_module(shared)
rgb = shared.rgb
# the lock screen's shapes, in its order
ASSETS = os.path.join(HERE, "..", "..", "..", "lock", "lockscreen", "frontend", "assets")
SHAPES = ("shape-flower", "glyph-hexagon", "glyph-lily", "glyph-leaf")

PLYMOUTH = """[Plymouth Theme]
Name=Hazel
Description=Hazel's lock screen, from the first moment
ModuleName=script

[script]
ImageDir=/usr/share/plymouth/themes/hazel
ScriptFile=/usr/share/plymouth/themes/hazel/hazel.script
Font=JetBrainsMono Nerd Font 12
MonospaceFont=JetBrainsMono Nerd Font 12
"""


def smooth(size, draw):
    """A picture drawn at three times the size and shrunk."""
    big = Image.new("RGBA", (size[0] * 3, size[1] * 3), (0, 0, 0, 0))
    draw(ImageDraw.Draw(big), 3)
    return big.resize(size, Image.LANCZOS)


def outlines(path):
    """The points of an SVG path made of absolute M, L, H, V, C and Z commands, one list for each part."""
    parts, points = [], []
    for command, rest in re.findall(r"([MLHVCZ])([^MLHVCZ]*)", path):
        n = [float(v) for v in re.findall(r"-?\d*\.?\d+", rest)]
        if command == "M":
            points = [(n[0], n[1])]
            parts.append(points)
        elif command == "L":
            points += zip(n[::2], n[1::2])
        elif command == "H":
            points.append((n[0], points[-1][1]))
        elif command == "V":
            points.append((points[-1][0], n[0]))
        elif command == "C":
            for i in range(0, len(n), 6):
                a, b, c, d = points[-1], n[i:i + 2], n[i + 2:i + 4], n[i + 4:i + 6]
                for step in range(1, 25):
                    t = step / 24
                    points.append(tuple((1 - t) ** 3 * a[j] + 3 * (1 - t) ** 2 * t * b[j]
                                        + 3 * (1 - t) * t ** 2 * c[j] + t ** 3 * d[j] for j in (0, 1)))
    return parts


def shape(d, name, scale, colour):
    """One of the lock screen's shapes in the middle of a cell, "scale" pixels to the lock screen's one."""
    with open(os.path.join(ASSETS, name + ".svg"), encoding="utf-8") as f:
        svg = f.read()
    box = [float(v) for v in re.search(r'viewBox="([^"]+)"', svg).group(1).split()]
    left, top = (80 - box[2]) / 2, (80 - box[3]) / 2
    for tag in re.findall(r"<path[^>]*>", svg):
        stroke = re.search(r'stroke-width="([^"]+)"', tag)
        for part in outlines(re.search(r' d="([^"]+)"', tag).group(1)):
            points = [((left + x) * scale, (top + y) * scale) for x, y in part]
            if stroke:
                d.line(points, fill=colour, width=round(float(stroke.group(1)) * scale))
            else:
                d.polygon(points, fill=colour)


def cell(side, fill, line=None, dot=None, mark=None, ink=None):
    """A password cell as on the lock screen, where it is 80 wide: a small card set in from its place."""
    def draw(d, k):
        scale = side * k / 80
        d.rounded_rectangle([3 * scale, 3 * scale, 77 * scale - 1, 77 * scale - 1], radius=18 * scale,
                            fill=fill, outline=line, width=max(k, round(scale)))
        if dot:
            d.ellipse([35 * scale, 35 * scale, 45 * scale, 45 * scale], fill=dot)
        if mark:
            shape(d, mark, scale, ink)
    return smooth((side, side), draw)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out")
    parser.add_argument("--wallpaper")
    parser.add_argument("--size", default="1920x1200")
    args = parser.parse_args()
    width, height = (int(n) for n in args.size.split("x"))
    u = height / 1200
    with open(shared.PALETTE, encoding="utf-8") as f:
        colours = json.load(f)["dark"]
    surface, ink = colours["mSurface"], colours["mOnSurface"]
    os.makedirs(args.out, exist_ok=True)

    def save(image, name):
        image.save(os.path.join(args.out, name + ".png"), optimize=True)

    source = args.wallpaper or shared.chosen()
    base = (shared.ImageOps.fit(Image.open(os.path.expanduser(source)).convert("RGB"), (width, height), Image.LANCZOS)
            if source else Image.new("RGB", (width, height), rgb(surface)[:3]))
    # darkened as much as behind the lock screen
    save(Image.alpha_composite(base.convert("RGBA"), Image.new("RGBA", base.size, (0, 0, 0, 64))).convert("RGB"),
         "background")
    side = round(74 * u)
    save(cell(side, rgb(surface, 189), line=rgb(ink, 36)), "cell-empty")
    for i, mark in enumerate(SHAPES):
        save(cell(side, rgb(colours["mPrimary"]), mark=mark, ink=rgb(colours["mOnPrimary"])), f"cell-typed-{i}")
    save(cell(side, rgb(colours["mSecondary"]), dot=rgb(colours["mOnSecondary"])), "cell-next")
    save(cell(side, rgb(colours["mError"])), "cell-wrong")
    shutil.copy(os.path.join(HERE, "hazel.script"), args.out)
    with open(os.path.join(args.out, "hazel.plymouth"), "w", encoding="utf-8") as f:
        f.write(PLYMOUTH)


if __name__ == "__main__":
    main()
