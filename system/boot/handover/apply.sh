#!/bin/sh
# Keeps the boot splash on screen, as a still picture, until Hyprland draws over it.
#     apply.sh         set it up (asks for sudo)
#     apply.sh undo    back to how it was
# For computers that start Hyprland by itself after an automatic login on the first console. Nothing in the
# startup image or on the boot partition changes. Files that are replaced are kept in
# /var/lib/hazel-boot/handover, and with snapper a snapshot is made first.
set -eu
self=$(readlink -f "$0")
here=$(dirname "$self")
root=${HAZEL_ROOT:-}
saved=$root/var/lib/hazel-boot/handover
files="handover:/usr/local/lib/hazel/handover:755
hazel-handover.service:/etc/systemd/system/hazel-handover.service:644
plymouth-quit.conf:/etc/systemd/system/plymouth-quit.service.d/hazel.conf:644
plymouth-quit-wait.conf:/etc/systemd/system/plymouth-quit-wait.service.d/hazel.conf:644"
# written for this computer, from the automatic login it already has; sorts after the file that sets that up
login=/etc/systemd/system/getty@tty1.service.d/zz-hazel-quiet.conf

say() { printf '%s\n' "$*"; }
die() { printf '%s\n' "$*" >&2; exit 1; }
confirm() {
    printf '\n%s [y/N] ' "$1"
    read -r answer || answer=
    [ "$answer" = y ] || [ "$answer" = Y ] || die "Nothing was changed."
}

# the automatic login's own command, made to print nothing: no banner and no "(automatic login)" line
quiet_command() {
    systemctl cat getty@tty1.service 2>/dev/null | grep '^ExecStart=.*agetty.*--autologin' | tail -n1 |
        sed -e 's/ --skip-login//g; s/ --nonewline//g; s/ --noissue//g' -e 's/agetty /agetty --skip-login --nonewline --noissue /'
}

install_files() {
    for tool in plymouth systemctl pgrep; do
        command -v "$tool" >/dev/null || die "Missing $tool. Nothing was changed."
    done
    if systemctl is-enabled --quiet display-manager.service 2>/dev/null; then
        die "A login screen service is enabled here; it hands over from Plymouth itself. Nothing was changed."
    fi
    command=$(quiet_command)
    user=$(printf '%s\n' "$command" | sed -n 's/.*--autologin[ =]\([^ ]*\).*/\1/p')
    home=
    [ -z "$user" ] || home=$(getent passwd "$user" | cut -d: -f6)
    say "Will add:"
    printf '%s\n' "$files" | while IFS=: read -r _ to _; do say "    $to"; done
    if [ -n "$command" ]; then
        say "    $login   (the automatic login, with nothing printed)"
        [ -z "$home" ] || [ -e "$root$home/.hushlogin" ] || say "    $home/.hushlogin   (no \"Last login\" line)"
    else
        say "No automatic login found on the first console; its text is left as it is."
    fi
    confirm "Go ahead?"
    mkdir -p "$saved"
    if command -v snapper >/dev/null; then
        if snapper -c root create --description "before Hazel splash handover" >/dev/null 2>&1; then
            say "Snapshot made: before Hazel splash handover"
        else
            say "No snapshot could be made; going on with file copies only."
        fi
    fi
    printf '%s\n' "$files" | while IFS=: read -r from to mode; do
        copy=$saved/$from.before
        # kept once: a second run must not replace the original with our own file
        if [ -e "$root$to" ] && [ ! -e "$copy" ] && ! cmp -s "$here/$from" "$root$to"; then
            cp -p "$root$to" "$copy"
            say "Kept the old $to as $copy"
        fi
        install -D -m "$mode" "$here/$from" "$root$to"
    done
    if [ -n "$command" ]; then
        mkdir -p "$(dirname "$root$login")"
        printf '# Hazel: nothing printed over the boot splash\n[Service]\nExecStart=\n%s\n' "$command" >"$root$login"
        chmod 644 "$root$login"
        if [ -n "$home" ] && [ ! -e "$root$home/.hushlogin" ]; then
            install -m 644 -o "$user" -g "$(id -g "$user")" /dev/null "$root$home/.hushlogin"
            # remembered, so that undo removes only a file made here
            printf '%s\n' "$home/.hushlogin" >"$saved/hushlogin"
        fi
    fi
    systemctl daemon-reload
    if command -v systemd-analyze >/dev/null && [ -z "$root" ]; then
        systemd-analyze verify hazel-handover.service plymouth-quit.service plymouth-quit-wait.service 2>&1 |
            grep -iE 'hazel|plymouth|cycle' || :
    fi
    sync
    say
    say "Done. It works from the next start."
    say "To go back: sh $self undo"
}

undo() {
    say "Will remove Hazel's splash handover."
    confirm "Go ahead?"
    printf '%s\n' "$files" | while IFS=: read -r from to mode; do
        if [ -e "$saved/$from.before" ]; then
            install -D -m "$mode" "$saved/$from.before" "$root$to"
        else
            rm -f -- "$root$to"
        fi
    done
    rm -f -- "$root$login"
    if [ -f "$saved/hushlogin" ]; then
        rm -f -- "$root$(cat "$saved/hushlogin")"
        rm -f -- "$saved/hushlogin"
    fi
    for d in /etc/systemd/system/plymouth-quit.service.d /etc/systemd/system/plymouth-quit-wait.service.d /usr/local/lib/hazel; do
        rmdir "$root$d" 2>/dev/null || :
    done
    systemctl daemon-reload
    sync
    say "Done. Plymouth ends as it did before, from the next start."
}

case ${1:-} in
    "") [ -n "$root" ] || [ "$(id -u)" = 0 ] || exec sudo sh "$self"; install_files ;;
    undo) [ -n "$root" ] || [ "$(id -u)" = 0 ] || exec sudo sh "$self" undo; undo ;;
    *) die "usage: apply.sh [undo]" ;;
esac
