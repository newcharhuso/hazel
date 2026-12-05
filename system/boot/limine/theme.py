#!/usr/bin/env python3
"""Hazel's look for the Limine boot menu.

    theme.py OUT [--wallpaper PICTURE] [--size WIDTHxHEIGHT]

Writes wallpaper.png (the picture with a sidebar-like card for the menu to sit in), font.bin (an 8x16 code page
437 bitmap as Limine reads it: Terminus from the console fonts where installed, else drawn from the shell's
font) and hazel.conf (the lines for limine.conf) into OUT.
Without --wallpaper the one chosen in Hazel is used. Needs python-pillow and fontconfig.
"""
import argparse
import gzip
import json
import os
import struct
import subprocess

from PIL import Image, ImageDraw, ImageFont, ImageOps

HERE = os.path.dirname(os.path.realpath(__file__))
PALETTE = os.path.join(HERE, "..", "..", "..", "palette", "Hazel.json")
FAMILY = "JetBrainsMono Nerd Font"
# Fonts drawn dot by dot for this size, the best first; later ones fill in what earlier ones lack.
CONSOLE = ["/usr/share/kbd/consolefonts/" + name for name in ("Lat2-Terminus16.psfu.gz", "default8x16.psfu.gz")]


def read(path):
    try:
        with open(os.path.expanduser(path), encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def chosen():
    state = os.environ.get("XDG_STATE_HOME") or "~/.local/state"
    config = os.environ.get("XDG_CONFIG_HOME") or "~/.config"
    return (read(state + "/hazel/state.json").get("wallpapers", {}).get("*")
            or read(config + "/hazel/config.json").get("wallpaper"))


def font_file(style):
    return subprocess.run(["fc-match", "-f", "%{file}", f"{FAMILY}:style={style}"],
                          capture_output=True, text=True, check=True).stdout


def hex6(colour):
    return colour.lstrip("#").lower()


def rgb(colour, alpha=255):
    c = hex6(colour)
    return tuple(int(c[i:i + 2], 16) for i in (0, 2, 4)) + (alpha,)


def wallpaper(source, width, height, margin, surface, ink):
    if source:
        base = ImageOps.fit(Image.open(os.path.expanduser(source)).convert("RGB"), (width, height), Image.LANCZOS)
    else:
        base = Image.new("RGB", (width, height), rgb(surface)[:3])
    base = Image.alpha_composite(base.convert("RGBA"), Image.new("RGBA", base.size, rgb(surface, 48)))
    # The card is drawn at twice the size and shrunk, for smooth corners.
    layer = Image.new("RGBA", (width * 2, height * 2), (0, 0, 0, 0))
    # The menu sits in the middle of the screen, so the card need only be as wide as the menu.
    pad = margin - round(height * 0.025)
    half = min(width - 2 * pad, round(height * 1.05)) // 2
    radius = round(height * 0.03)
    ImageDraw.Draw(layer).rounded_rectangle([(width // 2 - half) * 2, pad * 2, (width // 2 + half) * 2, (height - pad) * 2],
                                            radius=radius * 2, fill=rgb(surface, 224), outline=rgb(ink, 40), width=3)
    return Image.alpha_composite(base, layer.resize(base.size, Image.LANCZOS)).convert("RGB")


def console_font(path):
    """The characters of an 8x16 console font (PSF with its table of characters), each as 16 bytes."""
    try:
        with gzip.open(path) as f:
            data = f.read()
    except OSError:
        return {}
    if data[:2] == b"\x36\x04":  # PSF 1
        mode, size = data[2], data[3]
        count, start, wide = 512 if mode & 1 else 256, 4, False
        if size != 16 or not mode & 6:
            return {}
    elif data[:4] == b"\x72\xb5\x4a\x86":  # PSF 2
        _, start, flags, count, size, height, width = struct.unpack_from("<7I", data, 4)
        wide = True
        if (width, height, size) != (8, 16, 16) or not flags & 1:
            return {}
    else:
        return {}
    table = data[start + count * size:]
    found = {}
    if wide:
        for number, entry in enumerate(table.split(b"\xff")[:count]):
            for char in entry.split(b"\xfe")[0].decode("utf-8", "ignore"):
                found.setdefault(char, data[start + number * size:start + (number + 1) * size])
    else:
        number, single = 0, True
        for (code,) in struct.iter_unpack("<H", table[:len(table) // 2 * 2]):
            if code == 0xFFFF:
                number, single = number + 1, True
            elif code == 0xFFFE:  # what follows are combinations, not single characters
                single = False
            elif single and number < count:
                found.setdefault(chr(code), data[start + number * size:start + (number + 1) * size])
    return found


def bitmap_font():
    """256 glyphs of 16 rows, one byte a row, in code page 437 order."""
    drawn = {}
    for path in reversed(CONSOLE):
        drawn.update(console_font(path))
    # The menu's tree ends in an arrow head, which the filling font draws far larger than Terminus' lines.
    if "─" in drawn and "►" not in console_font(CONSOLE[0]):
        middle = next(i for i, row in enumerate(drawn["─"]) if row)
        head = bytearray(16)
        for away, row in enumerate((0xFC, 0xF0, 0xC0)):
            head[middle - away] = head[middle + away] = row
        drawn["►"] = bytes(head)
    face = ImageFont.truetype(font_file("Medium"), 13)
    ascent, _ = face.getmetrics()
    # The first 32 places hold symbols, not control characters.
    low = " ☺☻♥♦♣♠•◘○◙♂♀♪♫☼►◄↕‼¶§▬↨↑↓→←∟↔▲▼"
    glyphs = [low[i] if i < 32 else bytes([i]).decode("cp437") for i in range(256)]
    glyphs[127] = "⌂"
    out = bytearray()
    for char in glyphs:
        if char in drawn:
            out += drawn[char]
            continue
        cell = Image.new("L", (8, 16), 0)
        draw = ImageDraw.Draw(cell)
        code = ord(char)
        if 0x2500 <= code <= 0x257F:
            lines(draw, char)  # drawn by hand so that neighbouring cells meet
        elif 0x2580 <= code <= 0x259F:
            blocks(draw, char)
        else:
            draw.text((0, 13 - ascent), char, font=face, fill=255)
        for y in range(16):
            row = 0
            for x in range(8):
                row |= (cell.getpixel((x, y)) > 105) << (7 - x)
            out.append(row)
    return bytes(out)


def lines(draw, char):
    # Which arms each box drawing character has: up, down, left, right. Double lines are drawn single.
    arms = {"─═": "lr", "│║": "ud", "┌╒╓╔": "dr", "┐╕╖╗": "dl", "└╘╙╚": "ur", "┘╛╜╝": "ul", "├╞╟╠": "udr",
            "┤╡╢╣": "udl", "┬╤╥╦": "dlr", "┴╧╨╩": "ulr", "┼╪╫╬": "udlr"}
    mine = next((v for k, v in arms.items() if char in k), "")
    ends = {"u": (3, 0), "d": (3, 15), "l": (0, 7), "r": (7, 7)}
    for arm in mine:
        draw.line([(3, 7), ends[arm]], fill=255)


def blocks(draw, char):
    solid = {"█": (0, 0, 7, 15), "▄": (0, 8, 7, 15), "▀": (0, 0, 7, 7), "▌": (0, 0, 3, 15), "▐": (4, 0, 7, 15)}
    if char in solid:
        draw.rectangle(solid[char], fill=255)
        return
    every = {"░": 4, "▒": 2, "▓": 1.34}.get(char)
    if every:
        for y in range(16):
            for x in range(8):
                if (x + 2 * y) % 4 < 4 / every:
                    draw.point((x, y), fill=255)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("out")
    parser.add_argument("--wallpaper")
    parser.add_argument("--size", default="1920x1200")
    args = parser.parse_args()
    width, height = (int(n) for n in args.size.split("x"))
    with open(PALETTE, encoding="utf-8") as f:
        colours = json.load(f)["dark"]
    term = colours["terminal"]
    surface, ink = colours["mSurface"], colours["mOnSurface"]
    margin = round(height * 0.17)
    scale = max(1, round(height / 620))  # text keeps its share of the screen
    os.makedirs(args.out, exist_ok=True)
    wallpaper(args.wallpaper or chosen(), width, height, margin, surface, ink).save(
        os.path.join(args.out, "wallpaper.png"), optimize=True)
    with open(os.path.join(args.out, "font.bin"), "wb") as f:
        f.write(bitmap_font())
    names = ("black", "red", "green", "yellow", "blue", "magenta", "cyan", "white")
    lines_ = [
        "interface_branding: hazel",
        f"interface_branding_colour: {hex6(colours['mPrimary'])}",
        f"interface_help_colour: {hex6(colours['mSecondary'])}",
        f"interface_help_colour_bright: {hex6(colours['mPrimary'])}",
        "wallpaper: boot():/hazel/wallpaper.png",
        "wallpaper_style: stretched",
        f"backdrop: {hex6(surface)}",
        "term_font: boot():/hazel/font.bin",
        "term_font_size: 8x16",
        "term_font_spacing: 0",  # the font brings its own
        f"term_font_scale: {scale}x{scale}",
        "term_palette: " + ";".join(hex6(term["normal"][n]) for n in names),
        "term_palette_bright: " + ";".join(hex6(term["bright"][n]) for n in names),
        # see-through: the card is part of the wallpaper
        f"term_background: ff{hex6(surface)}",
        f"term_foreground: {hex6(ink)}",
        f"term_background_bright: {hex6(colours['mSurfaceVariant'])}",
        f"term_foreground_bright: {hex6(ink)}",
        f"term_margin: {margin}",
        "term_margin_gradient: 0",
    ]
    with open(os.path.join(args.out, "hazel.conf"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines_) + "\n")


if __name__ == "__main__":
    main()
