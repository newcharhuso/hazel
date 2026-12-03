#!/bin/sh
# Shows the themed Limine menu in a virtual machine and saves a screenshot. Nothing on this computer's boot
# partition is read or written. Needs qemu-base and edk2-ovmf.
#     vm-test.sh OUT.png [--conf LIMINE_CONF] [--wallpaper PICTURE] [--size WIDTHxHEIGHT]
# With --conf, a copy of a real limine.conf gets the theme and is locked into Limine, as apply.sh does it;
# its entries name files the virtual machine doesn't have, so only the menu is looked at.
set -eu
here=$(dirname "$(readlink -f "$0")")
shot=$(realpath -m "${1:?usage: vm-test.sh OUT.png [options]}")
shift
real=
if [ "${1:-}" = --conf ]; then real=$(realpath "$2"); shift 2; fi
size=1920x1200
prev=
for a in "$@"; do [ "$prev" = --size ] && size=$a; prev=$a; done
for f in /usr/share/edk2/x64/OVMF_CODE.4m.fd /usr/share/edk2/x64/OVMF_VARS.4m.fd /usr/share/limine/BOOTX64.EFI; do
    [ -r "$f" ] || { echo "missing $f" >&2; exit 1; }
done
command -v qemu-system-x86_64 >/dev/null || { echo "missing qemu-system-x86_64" >&2; exit 1; }
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
esp=$work/esp
mkdir -p "$esp/EFI/BOOT" "$esp/hazel"
cp /usr/share/limine/BOOTX64.EFI "$esp/EFI/BOOT/"
python3 -I "$here/theme.py" "$work/theme" "$@"
cp "$work/theme/wallpaper.png" "$work/theme/font.bin" "$esp/hazel/"
if [ -n "$real" ]; then
    python3 -I "$here/merge.py" "$real" "$work/theme" | sed 's/^timeout:.*/timeout: no/' >"$esp/limine.conf"
    limine enroll-config "$esp/EFI/BOOT/BOOTX64.EFI" "$(b2sum "$esp/limine.conf" | cut -d' ' -f1)"
else
{
    echo "timeout: no"
    echo "interface_resolution: $size"
    cat "$work/theme/hazel.conf"
    # a menu shaped like a CachyOS one; the entries lead nowhere
    cat <<'EOF'

/+CachyOS
    //linux-cachyos
    protocol: efi
    path: boot():/EFI/BOOT/BOOTX64.EFI
    //linux-cachyos-lts
    protocol: efi
    path: boot():/EFI/BOOT/BOOTX64.EFI
    //linux-cachyos-eac
    protocol: efi
    path: boot():/EFI/BOOT/BOOTX64.EFI
    //Snapshots
    ///2026-12-03 18:57  before an update
    protocol: efi
    path: boot():/EFI/BOOT/BOOTX64.EFI

/EFI fallback
protocol: efi
path: boot():/EFI/BOOT/BOOTX64.EFI
EOF
} >"$esp/limine.conf"
fi
cp /usr/share/edk2/x64/OVMF_VARS.4m.fd "$work/vars.fd"
accel=tcg
[ -w /dev/kvm ] && accel=kvm
{
    sleep 12
    echo "screendump $work/screen.ppm"
    sleep 2
    echo quit
} | qemu-system-x86_64 -machine q35,accel=$accel -m 1024 -display none -net none -monitor stdio \
    -device VGA,vgamem_mb=64,xres="${size%x*}",yres="${size#*x}" \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/edk2/x64/OVMF_CODE.4m.fd \
    -drive if=pflash,format=raw,file="$work/vars.fd" \
    -drive format=raw,file=fat:rw:"$esp" >"$work/monitor.log" 2>&1
[ -s "$work/screen.ppm" ] || { cat "$work/monitor.log" >&2; exit 1; }
magick "$work/screen.ppm" "$shot"
echo "$shot"
