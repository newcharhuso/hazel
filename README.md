# Hazel

A card sidebar, shell and lock screen for **Hyprland**, on [Quickshell](https://quickshell.org).
The sidebar replaces the top bar and dock; every button stretches out of the bar into its own menu.

![The sidebar folding away as windows open, and unfolding on an empty workspace](media/sidebar.webp)

![The lock screen: typing, a wrong password, showing the text and unlocking](media/lock.webp)

**[Watch the whole demo](https://github.com/newcharhuso/hazel/raw/main/media/hazel-demo.mp4)** (102 seconds,
MP4, 5 MB, with stand-in data).

## Features

- A sidebar that is full on an empty workspace and folds to a narrow one when a window is tiled.
- A control center, and menus for apps, network, Bluetooth, sound, displays, calendar, phone and more.
- Notifications, wallpaper, idle handling, the password prompt for permissions, and a download list that also shows Steam and Heroic games.
- A Super+Tab window switcher, with optional previews, and [touchpad edge gestures](docs/details.md#touchpad-edge-gestures) for volume, brightness, windows and tracks.
- Nothing and CMF earphone settings in the Bluetooth menu, and the phone's battery on the sidebar, with a note to the phone when a download finishes.
- Desktop widgets, added by right clicking the desktop: a table that shows and edits a CSV or Excel file or a [Google Sheet](docs/details.md#google-sheets), sticky notes and the phone (KDE Connect) menu.
- A lock screen with a password field of rounded cells, and optional [boot screens](docs/boot.md) to match.
- Four [themes](#themes) that the lock screen, kitty, tmux and the windows can follow.

## Requirements

- **Hyprland 0.57 or newer, configured in Lua** (`hyprland.lua`). The shell does not work with a
  `hyprland.conf` setup.
- **Quickshell 0.3 or newer.**
- Developed on CachyOS (Arch). Other distributions should work with the matching packages, but are untested.

| For | Arch packages |
| --- | --- |
| Sidebar | `quickshell` `hyprland` `python` (3.11+) `libpulse` `networkmanager` `bluez` `bluez-utils` `upower` `power-profiles-daemon` `wl-clipboard` `libnotify` `ttf-jetbrains-mono-nerd` |
| Lock screen | `qt6-base` `qt6-declarative` (6.12+) `wayland`; to build: `cmake` `ninja` `gcc` |
| Optional | `brightnessctl` and `ddcutil` (brightness), `kdeconnect` (phone), `python-gobject` with a file chooser portal, or `zenity` or `kdialog` (file pickers), `sshfs` (phone storage), `mullvad`, NetworkManager, `tailscale`, `warp-cli`, `nordvpn` or `piactl` (VPN), `geoclue` with `python-gobject` (precise weather location), LibreOffice (formulas in Excel table widgets), `openssl` (Google Sheets table widgets), `vipsthumbnail`, ImageMagick or Pillow (a quick wallpaper picker), the Download Manager's `downloadsd` (downloads) |

```sh
sudo pacman -S --needed quickshell hyprland python libpulse networkmanager bluez bluez-utils upower \
  power-profiles-daemon wl-clipboard libnotify ttf-jetbrains-mono-nerd \
  qt6-base qt6-declarative wayland cmake ninja gcc
```

Menus and switches for optional parts appear only where those are installed.

## Try it

Without installing anything, on a running Hyprland:

```sh
git clone https://github.com/newcharhuso/hazel.git
cd hazel
./install.sh check      # what is there and what is missing
./install.sh try        # the sidebar on the focused screen, until Ctrl+C
./install.sh try lock   # the lock screen in a window; don't type your real password into it
```

`try` leaves your notifications, wallpaper, idle handling and Hyprland config as they are, but the
sidebar's switches are real ones.

## Install

Clone it where it should stay, since the clone is what runs, then:

```sh
./install.sh
```

It asks before each step and needs no root. The clipboard history it offers is stored unencrypted.
Afterwards remove any other bar, notification service, wallpaper or night light program from your Hyprland
autostart, check the keys below, and log out and in.

To update, `git pull`, and run `./install.sh` again if `lock/` changed. To remove it,
`./install.sh uninstall`; your settings are left.

<details>
<summary>Installing by hand</summary>

```sh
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

And in `hyprland.lua`, with the clone's path:

```lua
dofile("/path/to/hazel/hypr/hazel-shell.lua")
```

</details>

## Keys

| Keys | Opens |
| --- | --- |
| `SUPER`, `SUPER+R` | app launcher |
| `SUPER+D` | control center |
| `SUPER+V` | clipboard |
| `SUPER+W` | wallpaper |
| `SUPER+ALT+B` | restart the sidebar |
| `SUPER+Escape` | session menu |
| `SUPER+0` | CPU boost, only where `ppd-noboost.service` exists |

## Themes

Picked in Settings → Look. **Hazel** is warm and see-through; **Nothing** is black and white glass with dot-matrix
numbers; **NieR** is paper and ink with square panels, typed headings and a light and a dark mode; **Phantom** is
red, black and white with crooked slabs, cut-out letters and snappy menus. Each has its own animations. Two switches
let more follow the theme: "Terminals follow the theme" (kitty and tmux) and "Windows follow the theme" (corners,
gaps and shadows in Hyprland, your own values back when it is off). [Pictures of each theme](media/themes/),
[more in the details](docs/details.md#commands-and-themes).

![The sidebar and its Session menu in Hazel, Nothing, NieR light, NieR dark and Phantom](media/themes.jpg)

![The lock screen in the same five looks](media/themes-lock.jpg)

## Settings

The gear in the control center changes the sidebar's cards and looks, the clock, calendars, weather, and
idle, volume and notification behaviour. The rest is in
[`~/.config/hazel/config.json`](config.example.json).

## Screenshots

| | |
| --- | --- |
| ![Sidebar on an empty workspace](media/desktop.jpg) | ![Compact sidebar beside the themed file manager and terminal](media/terminal.jpg) |
| ![Control center](media/control-center.jpg) | ![Settings in the control center's place](media/settings.jpg) |
| ![Calendar with a holiday and a birthday marked](media/calendar.jpg) | ![Notifications with buttons and a reply](media/notifications.jpg) |
| ![Lock screen](media/lock-screen.jpg) | ![Disk password screen](media/disk-password.jpg) |
| ![Boot menu](media/boot-menu.jpg) | ![The calendar up close](media/calendar-close.jpg) |
| ![A desktop table widget showing an Excel sheet with tickboxes](media/widget-table.jpg) | ![Two sticky notes on the desktop, one formatted and one being written](media/widget-notes.jpg) |

![The control center opening its phone and battery pages](media/control.webp)

## More

- [Details](docs/details.md): settings, how things behave, commands and terminal themes, privacy, repository layout
- [Boot screens](docs/boot.md): boot menu, splash and disk password screen

## Disclaimer

Hazel's code is AI-generated, apart from what comes from others, credited below. This is about the code only:
the wallpaper in the pictures and the icons are other people's work. Read the code before you trust it with
your lock screen or boot menu.

## License and credits

Hazel is licensed under the [GNU General Public License, version 3 or later](LICENSE) (GPL-3.0-or-later): use,
change and share it freely, and whoever passes it on passes on the source too. Some parts keep their own:

- The lock screen in `lock/` is based on the one in
  [pond-interface](https://github.com/bflycomputer/pond-interface). It stays under pond's
  [BSD 3-Clause license](lock/LICENSE), Copyright (c) 2026 Butterfly Interaction Inc.;
  [what comes from where](lock/NOTICE.md).
- The [Tabler](https://tabler.io/icons) icons in `shell/fonts/` are [MIT](shell/fonts/tabler-icons-license.txt); the [Doto](https://github.com/oliverlalan/Doto) font there is [SIL OFL](shell/fonts/OFL-Doto.txt) and the [Material Icons](https://github.com/google/material-design-icons) font is [Apache 2.0](shell/fonts/material-icons-license.txt). `NierSans.ttf` is a Latin, Greek and Cyrillic cut of
  [M PLUS 1](https://github.com/coz-m/MPLUS_FONTS), [SIL OFL](shell/fonts/OFL-MPLUS1.txt). `Phantom*.ttf` are cuts of
  [Noto Sans and Noto Serif](https://github.com/notofonts/latin-greek-cyrillic), [SIL OFL](shell/fonts/OFL-Noto.txt).
  NieR:Automata belongs to Square Enix and Persona 5 to Atlus; the themes only take after their menus.

The wallpaper in the pictures is Frederic Edwin Church's *Twilight in the Wilderness* (1860), from the
[Cleveland Museum of Art](https://www.clevelandart.org/art/1965.233)'s open access collection (CC0).

The NieR wallpapers shown with the NieR themes in the introduction video are other people's work, from
[Wallpaper Abyss](https://wall.alphacoders.com/big.php?i=888559) and
[this r/nier post](https://www.reddit.com/r/nier/comments/635az2/some_yorha_wallpapers_i_did_earlier/). They are
not part of Hazel.
