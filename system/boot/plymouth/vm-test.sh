#!/bin/sh
# Runs the Hazel splash in a virtual machine: the running kernel with a small made-up startup image that only
# starts Plymouth and asks for a password. Nothing of this computer is read for it but the program files,
# and nothing is written outside OUT_DIR. Needs qemu-base, edk2-ovmf and mkinitcpio-busybox.
#     vm-test.sh OUT_DIR [--second WIDTHxHEIGHT] [--wallpaper PICTURE] [--size WIDTHxHEIGHT]
# --second adds another screen; its pictures are saved as NAME-2.png.
set -eu
here=$(dirname "$(readlink -f "$0")")
out=$(realpath -m "${1:?usage: vm-test.sh OUT_DIR [options]}")
shift
second=
if [ "${1:-}" = --second ]; then second=$2; shift 2; fi
size=1920x1200
prev=
for a in "$@"; do [ "$prev" = --size ] && size=$a; prev=$a; done
kernel=/usr/lib/modules/$(uname -r)/vmlinuz
work=$(mktemp -d)
trap 'cp "$work/serial.log" "$out/serial.log" 2>/dev/null; kill "${qemu:-}" 2>/dev/null || true; rm -rf -- "$work"' EXIT
root=$work/root
mkdir -p "$out" "$root/proc" "$root/sys" "$root/dev" "$root/run" "$root/tmp" "$root/etc/plymouth" "$root/bin" \
    "$root/usr/share/plymouth/themes" "$root/usr/share/fonts" "$root/var/lib/plymouth" "$root/var/log"
python3 -I "$here/build.py" "$root/usr/share/plymouth/themes/hazel" "$@"

# a program and the libraries it loads
take() {
    for f in "$@"; do
        [ -e "$root$f" ] && continue
        mkdir -p "$root$(dirname "$f")"
        cp -L "$f" "$root$f"
        for lib in $(ldd "$f" 2>/dev/null | grep -o '/[^ ]*'); do
            [ -e "$root$lib" ] || { mkdir -p "$root$(dirname "$lib")"; cp -L "$lib" "$root$lib"; }
        done
    done
}
take /usr/bin/plymouthd /usr/bin/plymouth /usr/lib/plymouth/script.so /usr/lib/plymouth/text.so \
    /usr/lib/plymouth/details.so /usr/lib/plymouth/label-freetype.so /usr/lib/plymouth/renderers/drm.so \
    /usr/lib/plymouth/renderers/frame-buffer.so /usr/lib/systemd/systemd-udevd /usr/bin/udevadm /usr/lib/initcpio/busybox \
    /usr/bin/mount /usr/bin/mkdir /usr/bin/sleep /usr/bin/grep /usr/bin/head /usr/bin/cat
for f in /usr/share/plymouth/themes/text/text.plymouth /usr/share/plymouth/themes/details/details.plymouth \
    /usr/share/plymouth/plymouthd.defaults /usr/lib/udev/rules.d/50-udev-default.rules /usr/lib/udev/rules.d/71-seat.rules; do
    mkdir -p "$root$(dirname "$f")"; cp "$f" "$root$f"
done
cp -r /usr/share/X11 "$root/usr/share/"
font=$(/usr/lib/plymouth/plymouth-font-file "JetBrainsMono Nerd Font 12")
cp "$font" "$root/usr/share/fonts/Plymouth.ttf"
cp "$font" "$root/usr/share/fonts/Plymouth-monospace.ttf"
cp "$(/usr/lib/plymouth/plymouth-font-file --bold "JetBrainsMono Nerd Font 12")" "$root/usr/share/fonts/Plymouth-monospace-bold.ttf"
# a second screen needs the virtual machine's own graphics driver, which is not built into the kernel
: >"$root/modules"
if [ -n "$second" ]; then
    mkdir -p "$root/ko"
    take /usr/bin/insmod
    for m in $(modprobe --show-depends bochs | awk '$1 == "insmod" {print $2}'); do
        name=$(basename "$m" .zst)
        zstd -dqc "$m" >"$root/ko/$name"
        echo "/ko/$name" >>"$root/modules"
    done
fi
printf '[Daemon]\nTheme=hazel\nShowDelay=0\nDeviceTimeout=3\nDeviceScale=1\n' >"$root/etc/plymouth/plymouthd.conf"
echo 'root:x:0:0::/:/bin/sh' >"$root/etc/passwd"
echo 'NAME=hazel' >"$root/etc/os-release"
: >"$root/etc/initrd-release"
cp /usr/lib/initcpio/busybox "$root/bin/busybox"
ln -s busybox "$root/bin/sh"
[ -e "$root/usr/lib64" ] || ln -s lib "$root/usr/lib64"
ln -s usr/lib "$root/lib"; ln -s usr/lib "$root/lib64"
cat >"$root/init" <<'INIT'
#!/bin/sh
export PATH=/usr/bin:/bin
mount -t proc proc /proc
mount -t sysfs sys /sys; mount -t devtmpfs dev /dev; mount -t tmpfs run /run
mkdir -p /dev/pts; mount -t devpts devpts /dev/pts
/usr/lib/systemd/systemd-udevd --daemon >/dev/null 2>&1
for m in $(cat /modules); do insmod "$m"; done
udevadm trigger --action=add; udevadm settle -t 5
plymouthd --mode=boot --kernel-command-line="splash plymouth.use-simpledrm" --debug --debug-file=/run/plymouth.log >/dev/null 2>&1
plymouth show-splash
echo HZ-SPLASH >/dev/ttyS0
sleep 5
echo HZ-ASK >/dev/ttyS0
answer=$(plymouth ask-for-password --prompt="Please enter passphrase for disk (test)")
echo "HZ-GOT length ${#answer}" >/dev/ttyS0
sleep 2
echo HZ-AGAIN >/dev/ttyS0
answer=$(plymouth ask-for-password --prompt="Please enter passphrase for disk (test)")
plymouth display-message --text="A message from the system"
echo HZ-DONE >/dev/ttyS0
sleep 4
grep -iE 'error|fail|parse' /run/plymouth.log | head -20 >/dev/ttyS0
echo HZ-END >/dev/ttyS0
sleep 60
INIT
chmod +x "$root/init"
(cd "$root" && find . -print0 | cpio --null -o -H newc --quiet) | gzip -1 >"$work/initrd.gz"

cp /usr/share/edk2/x64/OVMF_VARS.4m.fd "$work/vars.fd"
# CachyOS programs are built for newer processors than the machine QEMU makes up by itself
accel=tcg cpu=max
[ -w /dev/kvm ] && accel=kvm cpu=host
if [ -n "$second" ]; then
    set -- -device VGA,id=one,vgamem_mb=64,xres="${size%x*}",yres="${size#*x}" \
        -device secondary-vga,id=two,vgamem_mb=64,xres="${second%x*}",yres="${second#*x}"
else
    set -- -device VGA,id=one,vgamem_mb=64,xres="${size%x*}",yres="${size#*x}"
fi
mkfifo "$work/mon"
: >"$work/serial.log"
qemu-system-x86_64 -machine q35,accel=$accel -cpu $cpu -m 2048 -display none -net none -monitor stdio \
    "$@" -serial file:"$work/serial.log" \
    -drive if=pflash,format=raw,readonly=on,file=/usr/share/edk2/x64/OVMF_CODE.4m.fd \
    -drive if=pflash,format=raw,file="$work/vars.fd" \
    -kernel "$kernel" -initrd "$work/initrd.gz" -append "quiet splash plymouth.ignore-serial-consoles plymouth.use-simpledrm" \
    <"$work/mon" >"$work/monitor.log" 2>&1 &
qemu=$!
exec 3>"$work/mon"
wait_for() {
    n=0
    while ! grep -q "$1" "$work/serial.log"; do
        n=$((n + 1)); [ $n -gt 120 ] && return 1
        sleep 0.5
    done
}
shot() {
    echo "screendump $work/$1.ppm one" >&3; sleep 1.5; magick "$work/$1.ppm" "$out/$1.png"
    [ -z "$second" ] && return 0
    echo "screendump $work/$1-2.ppm two" >&3; sleep 1.5; magick "$work/$1-2.ppm" "$out/$1-2.png"
}
keys() { for k in "$@"; do echo "sendkey $k" >&3; sleep 0.2; done; }
ok=1
if wait_for HZ-SPLASH; then
    sleep 2.3; shot splash
    wait_for HZ-ASK; sleep 1.5; shot asked
    keys h a z e l; sleep 0.8; shot typing
    keys ret; wait_for HZ-AGAIN; sleep 1.5; shot refused
    keys a b c d e f g h i j k l m n o; sleep 0.8; shot long
    keys ret; wait_for HZ-DONE; sleep 1.5; shot message
    wait_for HZ-END || true
else
    ok=0
    shot failed || true
fi
echo quit >&3
wait $qemu || true
cp "$work/serial.log" "$out/serial.log"
grep -a 'HZ-' "$out/serial.log" || true
[ $ok = 1 ]
