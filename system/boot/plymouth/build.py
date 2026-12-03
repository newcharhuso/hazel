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
import shutil

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.realpath(__file__))
# the Limine theme already knows where the wallpaper, palette and font are
spec = importlib.util.spec_from_file_location("limine_theme", os.path.join(HERE, "..", "limine", "theme.py"))
shared = importlib.util.module_from_spec(spec)
spec.loader.exec_module(shared)
rgb = shared.rgb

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


def card(width, height, lines, surface, ink, u):
    """A sidebar card holding centred lines of (text, size, colour, weight)."""
    def draw(d, k):
        d.rounded_rectangle([1, 1, width * k - 2, height * k - 2], radius=round(26 * u) * k,
                            fill=rgb(surface, 214), outline=rgb(ink, 36), width=k * max(1, round(1.5 * u)))
        faces = [ImageFont.truetype(shared.font_file(weight), round(size * u) * k) for _, size, _, weight in lines]
        gap = round(14 * u) * k
        tall = [sum(face.getmetrics()) for face in faces]
        y = (height * k - sum(tall) - gap * (len(lines) - 1)) // 2
        for (text, _, colour, _), face, h in zip(lines, faces, tall):
            d.text((width * k // 2, y), text, font=face, fill=rgb(colour), anchor="ma")
            y += h + gap
    return smooth((width, height), draw)


def cell(side, fill, dot, ink):
    def draw(d, k):
        edge = [0, 0, side * k - 1, side * k - 1]
        if fill:
            d.rectangle(edge, fill=rgb(fill))
            r = side * k // 11
            c = side * k // 2
            d.ellipse([c - r, c - r, c + r, c + r], fill=rgb(dot))
        else:
            d.rectangle(edge, outline=rgb(ink, 120), width=max(k, side * k // 48))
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
    term = colours["terminal"]
    surface, ink, soft = colours["mSurface"], colours["mOnSurface"], colours["mOnSurfaceVariant"]
    dark = colours["mOnPrimary"]
    os.makedirs(args.out, exist_ok=True)

    def save(image, name):
        image.save(os.path.join(args.out, name + ".png"), optimize=True)

    source = args.wallpaper or shared.chosen()
    base = (shared.ImageOps.fit(Image.open(os.path.expanduser(source)).convert("RGB"), (width, height), Image.LANCZOS)
            if source else Image.new("RGB", (width, height), rgb(surface)[:3]))
    save(Image.alpha_composite(base.convert("RGBA"), Image.new("RGBA", base.size, rgb(surface, 84))).convert("RGB"),
         "background")
    side = round(74 * u)
    save(cell(side, None, None, ink), "cell-empty")
    save(cell(side, term["normal"]["magenta"], dark, ink), "cell-typed")
    save(cell(side, colours["mSecondary"], dark, ink), "cell-next")
    save(cell(side, colours["mError"], dark, ink), "cell-wrong")
    big = (round(520 * u), round(150 * u))
    save(card(*big, [("Disk password", 40, ink, "Bold"), ("unlocks this computer", 19, soft, "Regular")], surface, ink, u), "card-password")
    save(card(*big, [("Try again", 40, colours["mError"], "Bold"), ("that password did not unlock it", 19, soft, "Regular")], surface, ink, u), "card-wrong")
    for name, text in (("boot", "starting"), ("shutdown", "shutting down"), ("reboot", "restarting")):
        save(card(round(300 * u), round(78 * u), [(text, 22, ink, "Medium")], surface, ink, u), "card-" + name)
    shutil.copy(os.path.join(HERE, "hazel.script"), args.out)
    with open(os.path.join(args.out, "hazel.plymouth"), "w", encoding="utf-8") as f:
        f.write(PLYMOUTH)


if __name__ == "__main__":
    main()
