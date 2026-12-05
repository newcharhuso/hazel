# Boot screens

[Back to the README](../README.md)

![The disk password screen](../media/disk-password.jpg)

![The boot menu](../media/boot-menu.jpg)

All optional, in `system/boot/`, and written for a CachyOS-like setup. Each script shows what it will
change, asks first and has an `undo`. They draw from the wallpaper chosen in Hazel, so run them again
after changing it. They change how the computer starts: read the script first, and keep a USB stick that
can boot.

| Script | Does | Expects |
|---|---|---|
| `sh system/boot/limine/apply.sh` | themes the Limine boot menu; entries stay as they are | Limine with its config locked in (`ENABLE_ENROLL_LIMINE_CONFIG=yes`), `sbctl`, `python-pillow` |
| `sh system/boot/plymouth/apply.sh` | splash and disk password screen, for the running kernel only; `all` for every kernel | the above, `limine-mkinitcpio-hook`, Plymouth already in the startup image |
| `sh system/boot/handover/apply.sh` | keeps the splash, as a still picture, until Hyprland takes the screen; quietens the automatic login | Hyprland started after an automatic login on the first console, no login screen service |

`limine/vm-test.sh` and `plymouth/vm-test.sh` show the results in a virtual machine first
(`qemu-base`, `edk2-ovmf`, `mkinitcpio-busybox`).

The password screen looks like the lock screen's field and carries no text: the cells fill as you type, and
all of them turn red after a wrong password. Messages from the system and other questions, such as a security
key's PIN, are written out.

**If the password screen misbehaves,** `Esc` switches to a plain text prompt. That does not help if
Plymouth or the graphics driver has stopped. A kernel still on the old splash, an older snapshot in the
boot menu or a USB stick are the other ways in.

**For the handover,** the shell must print nothing before Hyprland starts. Start it first in your shell's
startup file and send its messages elsewhere:

```sh
if [ "$(tty)" = "/dev/tty1" ]; then
  mkdir -p ~/.cache
  start-hyprland >| ~/.cache/hyprland-start.log 2>&1
fi
```

If Hyprland has not taken the screen within 25 seconds, the text console comes back. The quiet login also
creates `~/.hushlogin`.

**A short black screen remains** between the splash and the desktop. Matching refresh rates or the
background colour did not remove it here; it appears to come from Hyprland's first screen setup.
[Omarchy carries patches](https://github.com/omacom/omarchy-pkgs/pull/3719) for Aquamarine and
[Hyprland](https://github.com/omacom/omarchy-pkgs/pull/3722) aimed at this, and says it means to send
changes upstream. Worth another look after later Hyprland releases.
