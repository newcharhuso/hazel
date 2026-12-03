#!/bin/sh
# Puts the Hazel splash and disk password screen on this computer. Run it as yourself:
#     apply.sh         the kernel you are running only; the other kernels keep the old splash to fall back on
#     apply.sh all     every kernel, once the new screen has unlocked your disk
#     apply.sh undo    back to the splash used before
# It shows what it will do and asks first. Needs Plymouth already in the startup image, limine-mkinitcpio-hook
# and sbctl. Originals are kept in /var/lib/hazel-boot/plymouth.
set -eu
self=$(readlink -f "$0")
here=$(dirname "$self")
# read, not sourced: the file holds lines plain sh stops at
esp=$(sed -n 's/^ESP_PATH=//p' /etc/default/limine 2>/dev/null | tr -d "\"'" | tail -n1)
[ -n "$esp" ] || esp=/boot
conf=$esp/limine.conf
loader=$esp/EFI/limine/limine_x64.efi
saved=/var/lib/hazel-boot/plymouth
settings=/etc/plymouth/plymouthd.conf
theme=/usr/share/plymouth/themes/hazel

say() { printf '%s\n' "$*"; }
die() { printf '%s\n' "$*" >&2; exit 1; }
confirm() {
    printf '\n%s [y/N] ' "$1"
    read -r answer || answer=
    [ "$answer" = y ] || [ "$answer" = Y ] || die "Nothing was changed."
}
locked() { grep -qa "$(b2sum "$conf" | cut -d' ' -f1)" "$loader"; }
signed() { sbctl verify "$loader" 2>/dev/null | grep -q 'is signed'; }
# the startup images of a kernel's menu entry, as "path hash"
images() {
    sed -n 's/^[[:space:]]*module_path:[[:space:]]*boot():\([^#]*\)#\([0-9a-f]*\).*$/\1 \2/p' "$conf" |
        grep "/$1/" | sort -u
}
checks() {
    for tool in limine-mkinitcpio limine-enroll-config lsinitcpio sbctl b2sum plymouth-set-default-theme; do
        command -v "$tool" >/dev/null || die "Missing $tool. Nothing was changed."
    done
    grep -q '^ENABLE_ENROLL_LIMINE_CONFIG=yes' /etc/default/limine ||
        die "Limine's config is not locked into it by this system's tools. Nothing was changed."
    { locked && signed; } || die "The boot menu is not locked and signed as expected right now. Nothing was changed."
}

# rebuilds one kernel's startup image; if the result is not right, the old one goes back
rebuild() {
    pkg=$1
    list=$(images "$pkg")
    [ "$(printf '%s\n' "$list" | grep -c .)" = 1 ] || { say "Could not tell which startup image $pkg uses."; return 1; }
    image=$esp${list% *}
    keep=$saved/last
    # set -e does not reach in here, and nothing may be rebuilt without these copies
    { mkdir -p "$keep" && cp "$image" "$keep/initramfs" && cp "$conf" "$keep/limine.conf" &&
        cp "$loader" "$keep/limine_x64.efi"; } || { say "Could not keep a copy of the old startup image."; return 1; }
    lsinitcpio "$keep/initramfs" | grep -E '\.ko(\.|$)|cryptsetup' | sort >"$keep/needed"
    [ -s "$keep/needed" ] || { say "Could not read the old startup image."; return 1; }

    # this tool reports success even when a build fails, so the result is looked at instead
    limine-mkinitcpio "$pkg" || true

    now=$(images "$pkg")
    image=$esp${now% *}
    wrong=
    if [ -z "$now" ] || [ ! -s "$image" ]; then
        wrong="there is no startup image"
    elif [ "$(b2sum "$image" | cut -d' ' -f1)" != "${now#* }" ]; then
        wrong="the menu and the startup image do not match"
    elif ! { locked && signed; }; then
        wrong="the boot menu is not locked and signed"
    else
        lsinitcpio "$image" | sort >"$keep/new"
        missing=$(comm -23 "$keep/needed" "$keep/new" | head -n5)
        if [ -n "$missing" ]; then
            wrong="the new image lacks: $missing"
        elif ! grep -qx "usr/share/plymouth/themes/$2/$2.plymouth" "$keep/new"; then
            wrong="the new image does not hold the $2 splash"
        else
            # a failed build leaves the old image, which on a second run already names this splash
            unpacked=$(mktemp -d)
            (cd "$unpacked" && lsinitcpio -x "$image" >/dev/null 2>&1) || :
            cmp -s "$unpacked/usr/share/plymouth/themes/hazel/hazel.script" "$theme/hazel.script" ||
                wrong="the image still holds an earlier version of the splash"
            rm -rf -- "$unpacked"
        fi
    fi
    [ -n "$wrong" ] || return 0

    say "Not right: $wrong. Putting the old startup image back."
    cp "$keep/initramfs" "$esp${list% *}"
    cp "$keep/limine.conf" "$conf"
    cp "$keep/limine_x64.efi" "$loader"
    if limine-enroll-config && locked && signed &&
        [ "$(b2sum "$esp${list% *}" | cut -d' ' -f1)" = "${list#* }" ]; then
        say "The old startup image is back."
    else
        say "COULD NOT CONFIRM that the old state is back. Do NOT reboot; keep this output."
    fi
    return 1
}

put_settings_back() {
    if [ -f "$saved/plymouthd.conf" ]; then
        cp "$saved/plymouthd.conf" "$settings"
    else
        rm -f "$settings"
    fi
}

install_theme() {
    built=$1 which=$2
    checks
    running=$(pacman -Qqo "/usr/lib/modules/$(uname -r)/modules.builtin" 2>/dev/null) ||
        die "The running kernel has been replaced by an update. Reboot first. Nothing was changed."
    say "Splash now: $(plymouth-set-default-theme)"
    if [ "$which" = all ]; then
        say "Will set the Hazel splash and rebuild the startup image of every kernel."
    else
        say "Will set the Hazel splash and rebuild the startup image of $running only."
        say "Other kernels in the boot menu stay as they are."
    fi
    confirm "Go ahead?"

    mkdir -p "$saved"
    if [ ! -f "$saved/plymouthd.conf" ] && [ -f "$settings" ] && ! grep -q '^Theme=hazel' "$settings"; then
        cp "$settings" "$saved/plymouthd.conf"
    fi
    mkdir -p "$theme"
    rm -f -- "$theme"/*    # pictures an earlier version used would go into the startup image too
    cp "$built"/* "$theme/"
    chmod 755 "$theme"
    chmod 644 "$theme"/*
    cp "$settings" "$saved/before-this-run.conf" 2>/dev/null || :
    # DeviceScale: the pictures are made for the panel's own pixels, so Plymouth must not enlarge them
    printf '[Daemon]\nTheme=hazel\nDeviceScale=1\n' >"$settings.new"
    if [ -f "$settings" ]; then
        { cat "$settings.new"; grep -vE '^[[:space:]]*(\[Daemon\]|Theme=|DeviceScale=)' "$settings" || :; } >"$settings.hazel"
        mv "$settings.hazel" "$settings"
        rm -f "$settings.new"
    else
        mv "$settings.new" "$settings"
    fi
    chmod 644 "$settings"

    if ! rebuild "$running" hazel; then
        if [ -f "$saved/before-this-run.conf" ]; then cp "$saved/before-this-run.conf" "$settings"; else put_settings_back; fi
        die "The Hazel splash was not applied."
    fi
    if [ "$which" = all ]; then
        for dir in /usr/lib/modules/*/; do
            pkg=$(pacman -Qqo "${dir}modules.builtin" 2>/dev/null) || continue
            [ "$pkg" = "$running" ] && continue
            if [ -z "$(images "$pkg")" ]; then
                say "$pkg has no entry in this menu; left alone."
                continue
            fi
            rebuild "$pkg" hazel || die "$running has the Hazel splash; $pkg could not be rebuilt."
        done
    fi
    sync
    say
    say "Done. The Hazel splash is in place for $([ "$which" = all ] && echo "every kernel in the menu" || echo "$running")."
    say "To go back: sh $self undo"
}

undo() {
    checks
    [ -d "$saved" ] || die "Nothing to undo."
    say "Will set the splash used before and rebuild every kernel's startup image."
    confirm "Go ahead?"
    put_settings_back
    limine-mkinitcpio || true
    { locked && signed; } || die "COULD NOT CONFIRM the boot menu is locked and signed. Do NOT reboot; keep this output."
    back=$(plymouth-set-default-theme)
    for dir in /usr/lib/modules/*/; do
        pkg=$(pacman -Qqo "${dir}modules.builtin" 2>/dev/null) || continue
        now=$(images "$pkg")
        [ -n "$now" ] || continue
        if lsinitcpio "$esp${now% *}" | grep -q 'usr/share/plymouth/themes/hazel/'; then
            die "$pkg still holds the Hazel splash: its rebuild failed. It was left as it is; keep this output."
        fi
    done
    sync
    say "Done. The splash is $back again."
}

case ${1:-} in
    --install) [ "$(id -u)" = 0 ] || die "--install needs root"; install_theme "$2" "$3" ;;
    undo) [ "$(id -u)" = 0 ] || exec sudo sh "$self" undo; undo ;;
    "" | all)
        [ "$(id -u)" != 0 ] || die "Run it as yourself, not with sudo: it reads your wallpaper, then asks for sudo."
        size=$(cat /sys/class/drm/card*-eDP-*/modes 2>/dev/null | head -n1)
        [ -n "$size" ] || size=1920x1080
        work=$(mktemp -d)
        trap 'rm -rf -- "$work"' EXIT
        python3 -I "$here/build.py" "$work/theme" --size "$size"
        say "Splash drawn for $size. Your password is needed to install it."
        sudo sh "$self" --install "$work/theme" "${1:-one}"
        ;;
    *) die "usage: apply.sh [all|undo]" ;;
esac
