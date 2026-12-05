#!/bin/sh
# Tries, installs and removes Hazel, from wherever this folder is. Nothing is installed without a question.
#     ./install.sh check       what is there and what is missing
#     ./install.sh try         the sidebar for a look, on one screen, until Ctrl+C; installs nothing
#     ./install.sh try lock    the lock screen in a window (builds its plugin inside this folder only)
#     ./install.sh             install
#     ./install.sh uninstall   take out what install put in
set -u
here=$(dirname "$(readlink -f "$0")")
share=${XDG_DATA_HOME:-$HOME/.local/share}
hyprland=${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprland.lua
mark="-- added by Hazel's install.sh"

say() { printf '%s\n' "$*"; }
die() { say "hazel: $*" >&2; exit 1; }
ask() {
    printf '%s [y/N] ' "$1"
    read -r reply || return 1
    case $reply in y | Y | yes) return 0 ;; *) return 1 ;; esac
}
have() { command -v "$1" >/dev/null 2>&1; }

# report LABEL command:package ...
report() {
    label=$1
    shift
    lacking=
    for pair in "$@"; do
        have "${pair%%:*}" || lacking="$lacking ${pair#*:}"
    done
    if [ -z "$lacking" ]; then say "  $label: all there"; else say "  $label, missing:$lacking"; fi
}

check() {
    say "Needed by the sidebar (names are Arch packages):"
    report required quickshell:quickshell hyprctl:hyprland python3:python
    report "parts of it" pactl:libpulse nmcli:networkmanager bluetoothctl:bluez-utils upower:upower \
        powerprofilesctl:power-profiles-daemon wl-paste:wl-clipboard notify-send:libnotify
    have fc-list && ! fc-list | grep -q 'JetBrainsMono.*Nerd' && say "  font, missing: ttf-jetbrains-mono-nerd"
    say "Needed to build the lock screen (with qt6-base, qt6-declarative 6.12 or newer, and wayland):"
    report "build tools" cmake:cmake ninja:ninja c++:gcc
    say "Optional:"
    report extras brightnessctl:brightnessctl ddcutil:ddcutil kdeconnect-cli:kdeconnect zenity:zenity sshfs:sshfs
    [ -f "$hyprland" ] || say "No $hyprland: Hazel needs Hyprland configured in Lua."
}

required() {
    for tool in quickshell hyprctl python3; do
        have $tool || die "$tool is not installed. Run ./install.sh check."
    done
    python3 -I -c 'import sys; sys.exit(sys.version_info < (3, 11))' || die "Python 3.11 or newer is needed."
}

build_lock() {
    for tool in cmake ninja; do
        have $tool || { say "$tool is not installed."; return 1; }
    done
    cmake -S "$here/lock" -B "$here/lock/build" -G Ninja -DCMAKE_BUILD_TYPE=Release &&
        cmake --build "$here/lock/build" &&
        cmake --install "$here/lock/build"
}

# link TARGET NAME: never over something that is not this link already
link() {
    if [ -L "$2" ] && [ "$(readlink -f "$2")" = "$(readlink -f "$1")" ]; then return 0; fi
    if [ -e "$2" ] || [ -L "$2" ]; then
        say "$2 exists and is something else. Move it away and run this again."
        return 1
    fi
    mkdir -p "$(dirname "$2")" && ln -s "$1" "$2"
}
unlink_ours() {
    if [ -L "$2" ] && [ "$(readlink -f "$2")" = "$(readlink -f "$1")" ]; then
        rm -- "$2" && say "Removed $2"
    fi
}
service() {
    systemctl --user enable --now "$here/systemd/$1" && say "$1 is on." && return 0
    say "$1 could not be started. See: systemctl --user status $1"
    return 1
}

install_all() {
    required
    check
    say
    failed=
    if ask "Build and install the lock screen?"; then
        if build_lock && link "$here/lock" "$share/hazel-lock" && service hazel-lock.service; then :; else
            failed="$failed lock-screen"
        fi
    else
        say "Without it, Hazel's lock buttons and idle locking only say that nothing locked the screen."
        say "To use another locker, set \"lockCommand\" in ~/.config/hazel/config.json."
    fi
    if link "$here" "$share/hazel"; then
        if ask "Keep a clipboard history (stored unencrypted in ~/.local/state/hazel-clipboard)?"; then
            if ! have wl-paste; then say "wl-clipboard is missing."; failed="$failed clipboard"
            else service hazel-clipboard.service || failed="$failed clipboard"; fi
        fi
    else
        failed="$failed link"
    fi
    line="dofile([[$here/hypr/hazel-shell.lua]]) $mark"
    if [ -f "$hyprland" ] && grep -q 'hazel-shell\.lua' "$hyprland"; then
        say "$hyprland already loads Hazel."
    elif [ -f "$hyprland" ] && ask "Add Hazel's key bindings and autostart to $hyprland?"; then
        if cp "$hyprland" "$hyprland.before-hazel" && printf '\n%s\n' "$line" >>"$hyprland"; then
            say "Added. The file as it was: $hyprland.before-hazel"
        else
            failed="$failed hyprland.lua"
        fi
    else
        say "To start Hazel with Hyprland, add this line to hyprland.lua:"
        say "    $line"
    fi
    say
    [ -z "$failed" ] || die "Not everything worked:$failed. See the messages above."
    say "Done. Remove any other bar, notification service, wallpaper or night light program from your"
    say "Hyprland autostart, then log out and in. This folder is what runs: keep it where it is."
}

uninstall() {
    ask "Remove Hazel's services, links and its line in hyprland.lua?" || return 0
    for unit in hazel-lock.service hazel-clipboard.service; do
        [ "$(systemctl --user show -p FragmentPath --value $unit 2>/dev/null)" ] || continue
        systemctl --user disable --now $unit && say "Removed $unit"
    done
    unlink_ours "$here/lock" "$share/hazel-lock"
    unlink_ours "$here" "$share/hazel"
    if [ -f "$hyprland" ] && grep -qF -- "$mark" "$hyprland"; then
        if cp "$hyprland" "$hyprland.with-hazel"; then
            grep -vF -- "$mark" "$hyprland.with-hazel" >"$hyprland"
            if [ $? -le 1 ]; then say "Took Hazel's line out of $hyprland (before: $hyprland.with-hazel)"
            else say "COULD NOT edit $hyprland; the file as it was is $hyprland.with-hazel"; fi
        else
            say "$hyprland could not be backed up, so it was left alone."
        fi
    fi
    [ -f "$hyprland" ] && grep -n 'hazel-shell\.lua' "$hyprland" && say "Remove the line above from $hyprland yourself."
    say "Your settings stay: ~/.config/hazel, ~/.local/state/hazel*, ~/.cache/hazel, $share/hazel-calendars."
    say "The boot screens, if applied, have their own undo: sh system/boot/<name>/apply.sh undo"
}

case ${1:-install} in
    check) check ;;
    try)
        required
        if [ "${2:-}" = lock ]; then
            [ -f "$here/lock/qml/Pond/System/libpond_system.so" ] || build_lock || die "The lock screen could not be built."
            say "A window, not a real lock. Type anything (not your password) and press Enter."
            QML_IMPORT_PATH="$here/lock/qml" exec quickshell -p "$here/lock/lockscreen/preview.qml"
        fi
        say "The sidebar only: your notifications, wallpaper and idle handling stay as they are. Ctrl+C ends it."
        exec "$here/shell/hazel" try "${2:-}"
        ;;
    install) install_all ;;
    uninstall) uninstall ;;
    *) die "usage: install.sh [check | try [lock | monitor] | uninstall]" ;;
esac
