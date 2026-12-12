#!/usr/bin/python3
"""Writes a Neovim colour scheme from a palette (palette/<theme>.json): nvim.py PALETTE OUT [light|dark].

OUT is colors/hazel.lua inside a folder on Neovim's runtimepath (~/.local/state/hazel/nvim). It takes the same
terminal colours as kitty.py, so code in Neovim matches the terminal around it, and leaves the background to the
terminal. The shell runs this when "Terminals follow the theme" is on, then sends open Neovims SIGUSR1."""
import json, os, sys, tempfile

def build(palette, mode="dark"):
    d = palette.get(mode, palette["dark"]); t = d["terminal"]; n = t["normal"]; b = t["bright"]
    style = palette.get("style", {}); nier, phantom = style.get("nier"), style.get("phantom")
    fg, dim, grey = t["foreground"], d["mOnSurfaceVariant"], b["black"]
    # Phantom shouts its keywords, NieR keeps everything upright and plain, the others lean their comments.
    loud = {"bold": True} if phantom else {}
    lean = {} if nier else {"italic": True}
    hl = {
        "Normal": {"fg": fg}, "NormalNC": {"fg": fg}, "NormalFloat": {"fg": fg, "bg": d["mSurfaceVariant"]},
        "FloatBorder": {"fg": d["mOutline"], "bg": d["mSurfaceVariant"]}, "FloatTitle": {"fg": d["mPrimary"], "bold": True},
        "Cursor": {"fg": t["cursorText"], "bg": t["cursor"]}, "CursorLine": {"bg": d["mHover"]},
        "CursorColumn": {"bg": d["mHover"]}, "ColorColumn": {"bg": d["mHover"]},
        "LineNr": {"fg": grey}, "CursorLineNr": {"fg": d["mPrimary"], "bold": True}, "SignColumn": {},
        "Visual": {"fg": t["selectionFg"], "bg": t["selectionBg"]}, "Search": {"fg": t["background"], "bg": n["yellow"]},
        "CurSearch": {"fg": d["mOnPrimary"], "bg": d["mPrimary"], "bold": True}, "IncSearch": {"link": "CurSearch"},
        "MatchParen": {"fg": d["mPrimary"], "bold": True, "underline": not nier, "reverse": bool(nier)},
        "Pmenu": {"fg": fg, "bg": d["mSurfaceVariant"]}, "PmenuSel": {"fg": d["mOnPrimary"], "bg": d["mPrimary"], "bold": True},
        "PmenuSbar": {"bg": d["mHover"]}, "PmenuThumb": {"bg": d["mOutline"]},
        "StatusLine": {"fg": fg, "bg": d["mHover"]}, "StatusLineNC": {"fg": dim, "bg": d["mSurfaceVariant"]},
        "TabLine": {"fg": dim, "bg": d["mHover"]}, "TabLineSel": {"fg": d["mOnPrimary"], "bg": d["mPrimary"], "bold": True},
        "TabLineFill": {}, "WinSeparator": {"fg": d["mOutline"]}, "VertSplit": {"link": "WinSeparator"},
        "Folded": {"fg": dim, "bg": d["mHover"]}, "FoldColumn": {"fg": grey},
        "NonText": {"fg": grey}, "Whitespace": {"fg": grey}, "EndOfBuffer": {"fg": grey}, "Conceal": {"fg": grey},
        "Directory": {"fg": n["blue"], "bold": True}, "Title": {"fg": d["mPrimary"], "bold": True},
        "ErrorMsg": {"fg": n["red"], "bold": True}, "WarningMsg": {"fg": n["yellow"]}, "MoreMsg": {"fg": n["green"]},
        "Question": {"fg": n["green"]}, "ModeMsg": {"fg": fg, "bold": True}, "WildMenu": {"link": "PmenuSel"},
        "SpellBad": {"sp": n["red"], "undercurl": True}, "SpellCap": {"sp": n["yellow"], "undercurl": True},
        # Code
        "Comment": dict({"fg": grey}, **lean), "String": {"fg": n["green"]}, "Character": {"fg": n["green"]},
        "Constant": {"fg": n["cyan"]}, "Number": {"fg": n["cyan"]}, "Boolean": dict({"fg": n["cyan"]}, **loud),
        "Identifier": {"fg": fg}, "Function": {"fg": n["blue"]},
        "Statement": dict({"fg": n["magenta"]}, **loud), "Keyword": dict({"fg": n["magenta"]}, **loud),
        "Conditional": {"link": "Keyword"}, "Repeat": {"link": "Keyword"}, "Exception": {"fg": n["red"]},
        "Operator": {"fg": dim}, "Delimiter": {"fg": dim}, "PreProc": {"fg": n["yellow"]},
        "Type": {"fg": n["yellow"]}, "Special": {"fg": b["cyan"]}, "Tag": {"fg": n["blue"]},
        "Todo": {"fg": d["mOnPrimary"], "bg": d["mPrimary"], "bold": True}, "Error": {"fg": n["red"]},
        "Underlined": {"underline": True}, "@variable": {"fg": fg}, "@variable.member": {"fg": b["blue"]},
        "@property": {"fg": b["blue"]}, "@markup.heading": {"fg": d["mPrimary"], "bold": True},
        "@markup.link": {"fg": n["blue"], "underline": True}, "@markup.raw": {"fg": n["green"]},
        # Diagnostics and changes
        "DiagnosticError": {"fg": n["red"]}, "DiagnosticWarn": {"fg": n["yellow"]},
        "DiagnosticInfo": {"fg": n["blue"]}, "DiagnosticHint": {"fg": n["cyan"]}, "DiagnosticOk": {"fg": n["green"]},
        "DiagnosticUnderlineError": {"sp": n["red"], "undercurl": True}, "DiagnosticUnderlineWarn": {"sp": n["yellow"], "undercurl": True},
        "DiagnosticUnderlineInfo": {"sp": n["blue"], "undercurl": True}, "DiagnosticUnderlineHint": {"sp": n["cyan"], "undercurl": True},
        "Added": {"fg": n["green"]}, "Changed": {"fg": n["yellow"]}, "Removed": {"fg": n["red"]},
        "DiffAdd": {"fg": n["green"], "reverse": True}, "DiffChange": {"fg": n["yellow"]},
        "DiffDelete": {"fg": n["red"]}, "DiffText": {"fg": n["yellow"], "reverse": True},
    }
    lua = lambda v: "true" if v is True else "false" if v is False else json.dumps(v)
    lines = ["-- %s for Neovim, made by the Hazel shell from palette/%s.json (shell/nvim.py)." % (palette.get("name", "Hazel"), palette.get("name", "Hazel")),
             "vim.cmd('highlight clear')", "vim.g.colors_name = 'hazel'", "vim.o.background = %s" % json.dumps("light" if mode == "light" and "light" in palette else "dark"),
             "local hl = function(g, o) vim.api.nvim_set_hl(0, g, o) end"]
    for g, o in hl.items():
        lines.append("hl(%s, { %s })" % (json.dumps(g), ", ".join("%s = %s" % (k, lua(v)) for k, v in o.items())))
    for i, k in enumerate(["black", "red", "green", "yellow", "blue", "magenta", "cyan", "white"]):
        lines += ["vim.g.terminal_color_%d = %s" % (i, json.dumps(n[k])), "vim.g.terminal_color_%d = %s" % (i + 8, json.dumps(b[k]))]
    return "\n".join(lines) + "\n"

if __name__ == "__main__":
    with open(sys.argv[1]) as f: text = build(json.load(f), *sys.argv[3:4])
    out = os.path.abspath(sys.argv[2]); os.makedirs(os.path.dirname(out), exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(out))
    with os.fdopen(fd, "w") as f: f.write(text)
    os.replace(tmp, out)
