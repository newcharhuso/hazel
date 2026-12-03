#!/bin/sh
# Puts the Hazel look on the Limine boot menu, or takes it off again. Run as yourself; it asks for sudo.
#     apply.sh            build, show what would change, ask, then apply
#     apply.sh undo       put back the config and boot loader saved by the first apply
# Only global look options change. Limine's own tool then locks the new config into the boot loader and
# signs it; if that cannot be confirmed, the saved files are put back.
set -eu
here=$(dirname "$(readlink -f "$0")")
# read, not sourced: the file holds lines plain sh stops at
esp=$(sed -n 's/^ESP_PATH=//p' /etc/default/limine 2>/dev/null | tr -d "\"'" | tail -n1)
[ -n "$esp" ] || esp=/boot
conf=$esp/limine.conf
loader=$esp/EFI/limine/limine_x64.efi
saved=/var/lib/hazel-boot

die() { echo "hazel: $*" >&2; exit 1; }
as_root() { [ "$(id -u)" = 0 ] || die "this step needs sudo"; }

locked() { grep -qa "$(b2sum "$conf" | cut -d' ' -f1)" "$loader"; }
signed() { sbctl verify "$loader" 2>&1 | grep -q 'is signed'; }

put_back() {
    cp "$saved/limine.conf" "$conf"
    cp "$saved/limine_x64.efi" "$loader"
    sync -f "$conf"
    # lock and sign again, so that what is on disk agrees with itself
    limine-enroll-config && locked && signed
}

case ${1:-} in
    --install)
        as_root
        theme=$2
        for tool in limine limine-enroll-config sbctl b2sum python3; do
            command -v $tool >/dev/null || die "$tool is missing"
        done
        [ -f "$conf" ] && [ -f "$loader" ] || die "no Limine at $esp"
        grep -q '^ENABLE_ENROLL_LIMINE_CONFIG=yes' /etc/default/limine || die "this expects ENABLE_ENROLL_LIMINE_CONFIG=yes"
        locked || die "the current config is not the one locked into the boot loader; run limine-enroll-config first"
        signed || die "the current boot loader is not signed with your key"

        before=$(b2sum "$conf")
        new=$(mktemp)
        trap 'rm -f "$new"' EXIT
        # the pictures have to be in place for their hashes; until the config names them they are unused
        python3 -I "$here/merge.py" "$conf" "$theme" >"$new"
        echo "--- changes to $conf"
        diff -u "$conf" "$new" | cut -c1-110 || true
        printf 'Apply these changes? [y/N] '
        read -r answer
        [ "$answer" = y ] || die "nothing changed"
        [ "$(b2sum "$conf")" = "$before" ] || die "the config changed while you were reading (a new snapshot?); run this again"

        mkdir -p -m 700 "$saved"
        if [ ! -f "$saved/limine.conf" ]; then
            cp "$conf" "$saved/limine.conf"
            cp "$loader" "$saved/limine_x64.efi"
        fi
        cp "$conf" "$saved/limine.conf.last"
        mkdir -p "$esp/hazel"
        cp "$theme/wallpaper.png" "$theme/font.bin" "$esp/hazel/"
        cat "$new" >"$conf"
        sync -f "$conf"
        if limine-enroll-config && locked && signed; then
            echo "Done: the config is locked into the boot loader and the loader is signed. It shows at the next boot."
            echo "To undo: sh $here/apply.sh undo"
        else
            echo "hazel: locking or signing failed, putting the old files back" >&2
            if put_back; then die "put back; nothing changed"; fi
            die "COULD NOT CONFIRM the old files either. Do NOT reboot; show this output to whoever helps you."
        fi ;;
    --undo)
        as_root
        [ -f "$saved/limine.conf" ] || die "nothing was saved"
        # Only the look goes back: the entries stay those of today, as old ones may name kernels that are gone.
        new=$(mktemp)
        trap 'rm -f "$new"' EXIT
        python3 -I - "$saved/limine.conf" "$conf" >"$new" <<'PY'
import sys
old, now = (open(p, encoding="utf-8").read().split("\n") for p in sys.argv[1:])
first = lambda lines: next(i for i, line in enumerate(lines) if line.lstrip().startswith("/"))
sys.stdout.write("\n".join(old[:first(old)] + now[first(now):]))
PY
        cp "$conf" "$saved/limine.conf.last"
        cat "$new" >"$conf"
        sync -f "$conf"
        limine-enroll-config && locked && signed || die "COULD NOT CONFIRM the undo. Do NOT reboot; show this output to whoever helps you."
        echo "The old look is back." ;;
    undo)
        exec sudo sh "$here/apply.sh" --undo ;;
    "")
        [ "$(id -u)" != 0 ] || die "run this as yourself, without sudo"
        size=$(cat /sys/class/drm/card*-eDP-*/modes 2>/dev/null | head -n1)   # several cards may list the panel
        theme=$(mktemp -d)
        trap 'rm -rf -- "$theme"' EXIT
        python3 -I "$here/theme.py" "$theme" --size "${size:-1920x1080}"
        sudo sh "$here/apply.sh" --install "$theme" ;;
    *)
        die "usage: apply.sh [undo]" ;;
esac
