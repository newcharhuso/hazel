#!/usr/bin/python3
"""Writes a tmux colour file from a palette (palette/<theme>.json): tmux.py PALETTE OUT [light|dark].

The file is palette/tmux.conf, but for the theme in use. The shell runs this when "Terminals follow the theme" is
on, then has the running tmux source it and re-runs tpm, whose plugins fill in the status line's placeholders."""
import json, os, sys, tempfile

def mix(a, b, t):
    pa, pb = [int(a[i:i + 2], 16) for i in (1, 3, 5)], [int(b[i:i + 2], 16) for i in (1, 3, 5)]
    return "#%02x%02x%02x" % tuple(round(x * (1 - t) + y * t) for x, y in zip(pa, pb))

def build(palette, mode="dark"):
    d = palette.get(mode, palette["dark"]); style = palette.get("style", {})
    # The ends of a pill: round, square for NieR, slanted for Phantom (Nerd Font powerline signs).
    l, r = ("", "") if style.get("nier") else ("", "") if style.get("phantom") else ("", "")
    c = dict(primary=d["mPrimary"], onPrimary=d["mOnPrimary"], accent=d["mSecondary"], error=d["mError"],
             surface=d["mSurface"], ink=d["mOnSurface"], pill=d["mSurfaceVariant"], pillInk=d["mOnSurfaceVariant"],
             current=d["mHover"], currentInk=d["mOnHover"], outline=d["mOutline"], l=l, r=r)
    # The text of unfocused panes: halfway to the background (Hazel's own file has a hand-picked shade).
    c["faded"] = "#8f8775" if palette.get("name", "Hazel") == "Hazel" else mix(d["mOnSurface"], d["mSurface"], 0.45)
    name = palette.get("name", "Hazel")
    text = r'''# {name} for tmux, made by the Hazel shell from palette/{name}.json. Source it after palette/tmux.conf:
#   source-file -q ~/.local/state/hazel/tmux.conf
set -as terminal-features ",xterm-kitty:RGB"

set -g status-style "bg=default,fg={pillInk}"
set -g status-justify left
set -g status-left-length 200
set -g status-right-length 200
set -g status-left "#[fg={primary}]#{{?client_prefix,#[fg={accent}],}}{l}#[fg={onPrimary},bold]#{{?client_prefix,#[bg={accent}],#[bg={primary}]}} #S #[nobold,bg=default,fg={primary}]#{{?client_prefix,#[fg={accent}],}}{r} "
set -g window-status-separator " "
set -g window-status-current-style "default"
set -g window-status-format "#[fg={pill},bg=default]{l}#[fg={pillInk},bg={pill}] #I #W #[fg={pill},bg=default]{r}"
set -g window-status-current-format "#[fg={current},bg=default]{l}#[fg={currentInk},bg={current},bold] #I #W #[nobold,fg={current},bg=default]{r}"
set -g window-status-last-style "default"
set -g window-status-activity-style "fg={accent}"
set -g window-status-bell-style "fg={error}"
set -g status-right "#[fg={pill},bg=default]{l}#[fg={ink},bg={pill}]  #{{cpu -i 3}}    #{{mem}}   \U000f0084 #{{battery -p}} #[fg={pill},bg=default]{r}"

set -g message-style "bg={pill},fg={ink}"
set -g message-command-style "bg={pill},fg={ink}"
set -g mode-style "bg={primary},fg={onPrimary}"
set -g clock-mode-colour "{primary}"

set -g pane-border-lines single
set -g pane-border-style "fg={outline},bg=default"
set -g pane-active-border-style "fg={primary},bg=default"
set -g pane-border-indicators colour
# Fade the text in unfocused panes
set -g window-style "fg={faded}"
set -g window-active-style "fg=terminal"

set -g popup-border-lines {lines}
set -g popup-border-style "fg={outline}"
set -g menu-border-lines {lines}
set -g menu-border-style "fg={outline}"
set -g menu-style "bg={surface},fg={ink}"
set -g menu-selected-style "bg={primary},fg={onPrimary}"
'''
    return text.format(name=name, lines="single" if style.get("nier") or style.get("phantom") else "rounded", **c)

if __name__ == "__main__":
    with open(sys.argv[1]) as f: text = build(json.load(f), *sys.argv[3:4])
    out = os.path.abspath(sys.argv[2]); os.makedirs(os.path.dirname(out), exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(out))
    with os.fdopen(fd, "w") as f: f.write(text)
    os.replace(tmp, out)
