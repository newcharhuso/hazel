#!/bin/sh
# The terminal's opening view, drawn for the theme in use (Settings → Look). Call it from .zshrc or .bashrc:
#   sh ~/.local/share/hazel/shell/greet.sh
# It uses the terminal's 16 colours, which follow the theme when kitty does (see docs/details.md).
state="${XDG_STATE_HOME:-$HOME/.local/state}/hazel/settings.json"
config="${XDG_CONFIG_HOME:-$HOME/.config}/hazel/config.json"
pick() { sed -n "s/.*\"$1\": *\"\([A-Za-z]*\)\".*/\1/p" "$state" "$config" 2>/dev/null | head -n 1; }
theme=$(pick theme); mode=$(pick themeMode)

e=$(printf '\033'); b="$e[1m"; d="$e[2m"; r="$e[0m"
red="$e[31m"; grn="$e[32m"; yel="$e[33m"; blu="$e[34m"; mag="$e[35m"; cya="$e[36m"; wht="$e[37m"; inv="$e[7m"

user=$(id -un); host=$(cat /proc/sys/kernel/hostname 2>/dev/null)
distro=$(sed -n 's/^NAME="\{0,1\}\([^"]*\)"\{0,1\}$/\1/p' /etc/os-release 2>/dev/null)
kernel=$(uname -r)
up=$(uptime -p 2>/dev/null | sed 's/^up //')
mem=$(awk '/MemTotal/ {t=$2} /MemAvailable/ {a=$2} END {printf "%d / %d MiB", (t-a)/1024, t/1024}' /proc/meminfo)
when=$(date '+%A %e %B, %H:%M' | tr -s ' ')
upper() { printf '%s' "$1" | tr '[:lower:]' '[:upper:]'; }

case "$theme" in
Nothing)
    # Dot-matrix: the time in dots, a red dot for what is live.
    printf '\n'
    date '+%H:%M' | awk -v w="$wht" -v rr="$r" '
    BEGIN { split("111 101 101 101 111|010 110 010 010 111|111 001 111 100 111|111 001 111 001 111|101 101 111 001 001|111 100 111 001 111|111 100 111 101 111|111 001 001 001 001|111 101 111 101 111|111 101 111 001 111", g, "|") }
    { for (row = 1; row <= 5; row++) { line = "  "
        for (i = 1; i <= length($0); i++) { c = substr($0, i, 1)
          if (c == ":") { line = line (row == 2 || row == 4 ? "● " : "  ") ; continue }
          split(g[c + 1], rows, " "); bits = rows[row]
          for (k = 1; k <= 3; k++) line = line (substr(bits, k, 1) == "1" ? "● " : "· ")
          line = line "  " }
        print w line rr } }'
    printf '\n  %s●%s %s%s%s  ·  %s\n' "$red" "$r" "$b" "$user" "$r" "$when"
    printf '  %sup %s  ·  %s  ·  %s%s\n\n' "$d" "$up" "$kernel" "$mem" "$r" ;;
NieR)
    # A unit's report: a double rule, spaced capitals, square bullets, and YoRHa's salute.
    rule="═══════════════════════════════════════════════"
    printf '\n %s%s%s\n' "$wht" "$rule" "$r"
    printf ' %s■ S Y S T E M   R E P O R T%s %s[%s]%s\n' "$b" "$r" "$d" "$(upper "${mode:-light}")" "$r"
    printf ' %s───────────────────────────────────────────────%s\n' "$d" "$r"
    for line in "UNIT|$user@$host" "OS|$distro" "KERNEL|$kernel" "ACTIVE|$up" "MEMORY|$mem"; do
        printf '  %s▪%s %-8s %s\n' "$wht" "$r" "${line%%|*}" "${line#*|}"
    done
    printf ' %s───────────────────────────────────────────────%s\n' "$d" "$r"
    printf ' %s> Glory to mankind._%s\n\n' "$d" "$r" ;;
Phantom)
    # Cut-out letters that drop in one by one, then a slanted dialogue box with a name tag, as in the game's
    # conversations, typing out its "It's showtime!". Moves only on a real terminal, in under a second.
    moving=0; [ -t 1 ] && [ -z "$HAZEL_GREET_STILL" ] && moving=1
    nap() { [ $moving = 1 ] && sleep "$1"; }
    fill() { printf "%${2}s" "" | sed "s/ /$1/g"; }
    [ $moving = 1 ] && { printf '%s[?25l' "$e"; trap 'printf "%s[?25h%s" "$e" "$r"; exit 130' INT; }
    word=HELLO; i=0; printf '\n '
    while [ $i -lt ${#word} ]; do
        c=$(printf '%s' "$word" | cut -c $((i + 1)))
        case $((i % 3)) in 0) printf '%s%s %s %s' "$b" "$e[41;97m" "$c" "$r" ;; 1) printf '%s%s %s %s' "$b" "$e[47;30m" "$c" "$r" ;; 2) printf '%s%s %s %s' "$b" "$inv" "$c" "$r" ;; esac
        nap 0.035; i=$((i + 1))
    done
    printf '  %s★%s %s%s%s\n  %s' "$red" "$r" "$b" "$(upper "$user")" "$r" "$red"
    i=0; while [ $i -lt 9 ]; do printf '◢◤◢◤'; nap 0.008; i=$((i + 1)); done; printf '%s\n' "$r"
    for line in "HOST|$host" "OS|$distro" "KERNEL|$kernel" "UP|$up" "MEMORY|$mem"; do
        printf '  %s★%s %s%-7s%s %s\n' "$red" "$r" "$b" "${line%%|*}" "$r" "${line#*|}"; nap 0.022
    done
    # The box leans right: each row one column further left than the one above.
    say="IT'S SHOWTIME!"; inner=26
    printf '\n         %s◢%s%s %s %s%s◤%s\n' "$red" "$b" "$e[41;97m" "$(upper "$user")" "$r" "$red" "$r"; nap 0.03
    printf '      %s◢%s◤%s\n' "$wht" "$(fill █ $((inner + 2)))" "$r"; nap 0.015
    printf '     %s◢█%s%s%s█◤%s\n' "$wht" "$e[40m" "$(fill ' ' $inner)" "$r$wht" "$r"; nap 0.015
    printf '    %s◢%s◤%s\n' "$wht" "$(fill █ $((inner + 2)))" "$r"; nap 0.03
    printf '%s[2A%s[9G%s%s▶ ' "$e" "$e" "$b" "$e[40;97m"
    i=0; while [ $i -lt ${#say} ]; do printf '%s' "$(printf '%s' "$say" | cut -c $((i + 1)))"; nap 0.02; i=$((i + 1)); done
    printf '%s%s[2B\r\n' "$r" "$e"
    [ $moving = 1 ] && printf '%s[?25h' "$e" ;;
*)
    # Hazel: a soft box, the warm colours of the sidebar.
    printf '\n  %s╭────%s\n' "$yel" "$r"
    printf '  %s│%s  %sHello, %s%s\n' "$yel" "$r" "$b" "$user" "$r"
    for line in "${yel}|os|$distro" "${grn}|kernel|$kernel" "${cya}|up|$up" "${mag}|memory|$mem"; do
        col=${line%%|*}; rest=${line#*|}; key=${rest%%|*}; val=${rest#*|}
        printf '  %s│%s  %s●%s %-7s %s\n' "$yel" "$r" "$col" "$r" "$key" "$val"
    done
    printf '  %s╰────%s\n' "$yel" "$r"
    printf '  %s%s%s\n\n' "$d" "$when" "$r" ;;
esac
