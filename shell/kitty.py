#!/usr/bin/python3
"""Writes a kitty colour file from a palette (palette/<theme>.json): kitty.py PALETTE OUT [light|dark].

The file is the same as palette/kitty.conf for Hazel, but for the theme in use. The shell runs this when
"Terminals follow the theme" is on, then asks kitty to reload."""
import json, os, sys, tempfile

def build(palette, mode="dark"):
    d = palette.get(mode, palette["dark"]); t = d["terminal"]; n = t["normal"]; b = t["bright"]
    # NieR and Phantom are solid paper and ink: their terminal is not see-through. The other themes leave opacity to
    # kitty.conf (a background_opacity before the include), so that stays as you set it.
    style = palette.get("style", {})
    solid = style.get("nier") or style.get("phantom")
    # The round ends of a pill, from the Nerd Font's powerline signs; NieR's tabs are square, Phantom's slanted.
    left, right = ("", "") if style.get("nier") else ("\ue0ba", "\ue0bc") if style.get("phantom") else ("\ue0b6", "\ue0b4")
    pill = lambda fg, bg: "{fmt.fg._%s}{fmt.bg.default}%s{fmt.fg._%s}{fmt.bg._%s} {index} {title} {fmt.fg._%s}{fmt.bg.default}%s{fmt.fg.default}{fmt.bg.default} " % (bg[1:], left, fg[1:], bg[1:], bg[1:], right)
    lines = [
        "# %s for kitty, made by the Hazel shell from palette/%s.json. Include it from kitty.conf:" % (palette.get("name", "Hazel"), palette.get("name", "Hazel")),
        "#   include ~/.local/state/hazel/kitty.conf", "",
        "background            " + t["background"], "foreground            " + t["foreground"],
    ] + (["background_opacity    1.00"] if solid else []) + [
        "cursor                " + t["cursor"], "cursor_text_color     " + t["cursorText"],
        "selection_background  " + t["selectionBg"], "selection_foreground  " + t["selectionFg"],
        "url_color             " + n["blue"], "",
    ]
    for i, k in enumerate(["black", "red", "green", "yellow", "blue", "magenta", "cyan", "white"]):
        lines += ["color%d  %s" % (i, n[k]), "color%d %s" % (i + 8, b[k])]
    lines += [
        "", "mark1_foreground " + t["background"], "mark1_background " + t["cursor"], "",
        "window_padding_width  10", "active_border_color   " + d["mPrimary"], "inactive_border_color " + d["mOutline"],
        "window_border_width   1pt", "",
        "tab_bar_edge          bottom", "tab_bar_style         separator", 'tab_separator         ""',
        "tab_bar_margin_width  8", "tab_bar_margin_height 6.0 6.0", "tab_bar_background    none",
        "active_tab_font_style   bold", "inactive_tab_font_style normal",
        "active_tab_foreground   " + d["mOnPrimary"], "active_tab_background   " + d["mPrimary"],
        "inactive_tab_foreground " + d["mOnSurfaceVariant"], "inactive_tab_background " + d["mHover"],
        'active_tab_title_template "%s"' % pill(d["mOnPrimary"], d["mPrimary"]),
        'tab_title_template        "%s"' % pill(d["mOnSurfaceVariant"], d["mHover"]),
    ]
    return "\n".join(lines) + "\n"

if __name__ == "__main__":
    with open(sys.argv[1]) as f: text = build(json.load(f), *sys.argv[3:4])
    out = os.path.abspath(sys.argv[2]); os.makedirs(os.path.dirname(out), exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(out)); 
    with os.fdopen(fd, "w") as f: f.write(text)
    os.replace(tmp, out)
