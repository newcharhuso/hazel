# Hazel

A card sidebar, shell and lock screen for **Hyprland**, on [Quickshell](https://quickshell.org).
The sidebar replaces the top bar and dock; every button stretches out of the bar into its own menu.

Ported from [pond-interface](https://github.com/bflycomputer/pond-interface) (Butterfly
Interaction Inc.). The earlier version, a plugin for the Noctalia shell, is on the `noctalia` branch.

[![Watch the demo video](media/video-preview.jpg)](media/hazel-demo.mp4)

*The picture opens the demo video (80 seconds, with stand-in data).*

| | |
|---|---|
| ![Sidebar on an empty workspace](media/desktop.jpg) | ![Compact sidebar beside the themed file manager and terminal](media/terminal.jpg) |
| ![Control center](media/control-center.jpg) | ![Notifications with buttons and a reply](media/notifications.jpg) |
| ![Lock screen](media/lock-screen.jpg) | ![Boot menu](media/boot-menu.jpg) |
| ![Disk password screen](media/disk-password.jpg) | |

## Features

- A sidebar with **two views** and an animated change between them: full on an empty workspace, compact
  as soon as a window is tiled. Dock, workspaces, clock, media, tray, weather, a small month calendar and system load (as many of these as
  the screen's height allows).
- A **control center** (`SUPER+D`): switches, volume, every screen's brightness and night light, the
  calendar, the phone and what is playing.
- Menus for apps, session, clipboard, Wi-Fi, VPN, Bluetooth, sound, battery, displays, calendar,
  notifications, media, phone, downloads, wallpaper and tray items.
- The wallpaper, notifications with popups and Do Not Disturb, volume and brightness popups, idle
  locking, screen-off and suspend, staying awake, and the polkit password prompt.
- A **privacy indicator** while something uses the microphone, a camera or screen capture.
- A **lock screen** with clock, weather and media controls.
- Optional **boot screens** to match: the Limine menu, the splash and disk password screen, and the
  splash held until the desktop appears.

## Requirements

Developed on CachyOS with Hyprland 0.57 (Lua config) and Quickshell 0.3.2.

| For | Needed |
|---|---|
| Shell | `quickshell` 0.3 or newer, `hyprland`, `python` 3.11+, PipeWire with `libpulse` (`pactl`), `networkmanager`, `bluez`, `upower`, `power-profiles-daemon`, `wl-clipboard`, `libnotify`, a JetBrainsMono Nerd Font |
| Lock screen | `qt6-base`, `qt6-declarative`, `wayland`; to build: `cmake`, `ninja` |
| Optional | `brightnessctl` and `ddcutil` (brightness), `kdeconnect` (phone), `kdialog` or `zenity` (file pickers), `sshfs` (phone storage), `mullvad` (VPN), the Download Manager's `downloadsd` (downloads) |

Menus and switches for optional parts appear only where those are installed.

## Install

Clone to `~/gitd/hazel`, then:

```sh
cd ~/gitd/hazel

# build the lock screen's QML plugin
cmake -S lock -B lock/build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build lock/build
cmake --install lock/build

# link everything where it is expected
ln -s "$PWD/lock" ~/.local/share/hazel-lock
ln -s "$PWD" ~/.local/share/hazel   # the clipboard service runs its script from here

# lock screen and clipboard services
systemctl --user enable --now "$PWD"/systemd/*.service
```

Add the key bindings and autostart to `hyprland.lua`:

```lua
dofile(os.getenv("HOME") .. "/gitd/hazel/hypr/hazel-shell.lua")
```

The services start with `hyprland-session.target`; make sure your session starts that target.
Remove any other bar, notification service, wallpaper or night light program first.

```sh
shell/hazel                    # the whole shell
shell/hazel preview <monitor>  # sidebar only, beside another shell
shell/hazel menu network       # open or close a menu
shell/hazel dnd                # also: caffeine, night, boost
```

Terminals can match the bar: add `include ~/.local/share/hazel/palette/kitty.conf` at the end of
`kitty.conf`, and `source-file ~/.local/share/hazel/palette/tmux.conf` to `tmux.conf` before tpm runs.

For [Luciole](https://github.com/noctalia-dev/luciole), copy `palette/luciole-colors.toml` to
`~/.config/luciole/colors.toml`. For Helium or another Chromium browser, open its extensions page, turn on
developer mode and use "Load unpacked" on `palette/helium`.

## Boot screens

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

## Keys

| Keys | Opens |
|---|---|
| `SUPER`, `SUPER+R` | app launcher |
| `SUPER+D` | control center |
| `SUPER+V` | clipboard |
| `SUPER+W` | wallpaper |
| `SUPER+Escape` | session menu |
| `SUPER+0` | CPU boost, only where `ppd-noboost.service` exists |

## Make it yours

Settings go in `~/.config/hazel/config.json`; everything is optional
(see [`config.example.json`](config.example.json)).

- Day and month names follow the system's date locale (`LC_TIME`); the interface text is English. The calendar's
  week starts as the locale says, or on the day named in `"weekStart"`; a day picked at the bottom of the
  calendar menu overrides both.
- Workspaces shown per monitor follow your Hyprland workspace rules.
- Icons are [Tabler](https://tabler.io/icons), MIT, shipped in `shell/fonts/`.

## Details

Downloads come from the Download Manager's standalone engine, `downloadsd`:
the shell reads its snapshot, sends it `downloads-ctl` commands, edits `~/.config/downloads/config`, and draws
the lists, the approval prompt (with its chime) and the settings itself. Without the engine the menu says so.

Notifications offer what their sender does: opening on click, its buttons, and a reply line where it takes
inline replies, both in the popup and afterwards in the notifications menu while the sender keeps it open.

The shell is also the session's polkit agent: when a program needs permission, the password prompt opens
from the middle of the sidebar and stays until you answer or cancel it. Set `"polkit": false` in the
config to use another agent instead.

The load card shows memory, the processor and the graphics card. An NVIDIA card beside another one gets
its own row only while something uses it; Hazel does not ask a sleeping card, so it is not woken.

The battery menu can switch to balanced when the charger is pulled and return to your previous profile
when it is plugged in again (off unless you turn it on). Power saver is left as it is.

The shell waits for events instead of asking over and over: `shell/privacy.py` listens to the sound
server, Hyprland's screen-capture notices and the camera devices, and brightness changes come from
`udevadm`.

The phone menu shows a KDE Connect device's battery and signal, rings or pings it, sends the clipboard,
text, links and files (the file picker needs `kdialog` or `zenity`), opens its storage (`sshfs`) and
messages, and lists its notifications, which can be cleared or answered. Each control appears only where
the device offers it.

The sidebar, menus and popups are see-through, so the compositor's blur shows behind them; `"opacity"`
in the config sets how solid they are (0.2 to 1).

The dock's free cell adds an application to it (with every row full, a small button that shows on
hover), as does the corner button on an application in the
launcher (`Ctrl+D`). Right click a program in the dock for its windows (bring here, float, close), a new window, its desktop
actions, pinning, and its tray menu; middle click opens a new window.

The calendar shows events from iCalendar (`.ics`) files: import them from its header (the picker needs
`kdialog` or `zenity`; copies are kept in `~/.local/share/hazel-calendars`), or list files and folders under
`"calendars"` in the config. These are not synced; import a newer export to update. The menu lists linked files with the folder they come from, and says when one is
missing or unreadable.

An event held by several calendars is shown once. The header's duplicates button lists, day by day, entries that share a
title and time but differ in the room, and can show each such set as one; calendar files are not changed. The
list under the month keeps its height and scrolls.

A calendar can also be **followed** by its address, for one that offers an iCal address over HTTPS (in Google
Calendar: the calendar's settings, "Integrate calendar", "Secret address in iCal format"). Paste it behind the
link button in the calendar's header. It is fetched when the shell starts, every `"calendarRefresh"` minutes
(30) and on request; reading only. If fetching fails, the last copy stays and the menu says since when.

Days with a holiday are tinted pink and days with a birthday lime, recognised by an event's categories or title
(English, German and Turkish words). `"calendarKinds"` in the config adds your own, checked first: a list of
`{ "match": "exam|prüfung", "color": "#cba6f7" }`, where `match` is a regular expression.

The battery menu can limit charging where the hardware offers a long-life mode or a charge threshold;
changing it asks for your password.

The launcher shows pinned applications first, then the rest by how often you start them. Right click, or
`Ctrl+P`, pins and unpins.

On monitors at about 100% scale the shell draws at twice the size and shrinks the result, which smooths
small text and icons; `"supersample": false` turns that off.

CPU boost needs a small root service, in `system/ppd-noboost/` (`pkexec sh system/ppd-noboost/install.sh`).
It keeps boost off per core while power profiles stay switchable, which on `amd_pstate` requires the
system-wide boost switch to stay on; the service puts it back if something turns it off.

Where the `mullvad` command exists, the network menu also shows the VPN: connect, disconnect, reconnect,
choose a country or city, connect at startup and block traffic without it. A shield on the network button
shows its state, so the Mullvad window isn't needed.

Brightness uses the backlight of a built-in panel (`brightnessctl`) and DDC/CI on external monitors
(`ddcutil`, optional, with the `i2c-dev` module loaded and access to `/dev/i2c-*`); a screen with neither is
dimmed in software. Night light is set per screen or for all together, by `shell/gamma.py`, which needs
only Python and a compositor with `wlr-gamma-control`; no other night light program should run beside it.
In the sidebar, click the moon to switch it on this screen and scroll to warm it; scroll on the sun for
brightness. `shell/hazel night` toggles it everywhere. There is no night light schedule.

## Layout

| Folder | Contents |
|---|---|
| `shell/` | the Quickshell shell |
| `lock/` | the lock screen and its QML plugin sources |
| `systemd/` | `hazel-lock`, `hazel-clipboard` user services |
| `system/` | the optional `ppd-noboost` root service |
| `system/boot/` | the optional boot menu, splash and handover |
| `media/` | screenshots and the demo video |
| `palette/` | the Hazel colour palette |
| `hypr/` | key bindings and autostart |

## Privacy

- A followed calendar's address gives anyone who has it read access to that calendar. Hazel keeps it, with
  the fetched copy, in `~/.local/share/hazel-calendars/subscribed`, readable only by you and not encrypted.
  Copying it also puts it in the clipboard history; remove it there.
- Clipboard history is stored **unencrypted** in `~/.local/state/hazel-clipboard`, readable only by
  you. Copies that password managers mark as secret are skipped.
- The title, artist and cover of what is playing show on the lock screen. The lock screen itself makes no
  network requests: where a player only gives a web address, the shell fetches the cover and keeps just the
  current one in `~/.cache/hazel/art`.

## Credits and license

The lock screen, visual design and assets come from pond-interface, Copyright (c) 2026
Butterfly Interaction Inc., under the BSD 3-Clause license (see `LICENSE`). Internal QML module
names (`Pond.*`) and `POND_*` variables are kept from upstream.
