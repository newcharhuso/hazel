# Hazel

A card sidebar and lock screen for **Hyprland** with the **Noctalia** shell. The sidebar replaces
the top bar and dock; every button stretches out of the bar into its own menu.

Ported from [pond-interface](https://github.com/bflycomputer/pond-interface) (Butterfly
Interaction Inc.) and rebuilt as a Noctalia plugin.

![Full view](screenshots/desktop-full.png)

## Features

**Sidebar**
- **Two views** with an animated change between them: full on an empty workspace, compact as soon
  as a window is tiled. Special workspaces don't change the view.
- **App dock** (pinned and running, with a dot under running ones), **per-monitor workspace
  indicator**, clock, media, tray. A program with a tray item appears once, in the dock: right
  click opens its tray menu.
- **Do Not Disturb** and **caffeine** (no idle locking) toggles.
- **Privacy indicator** in the tray while something uses the microphone, a camera or screen
  capture; point at it to see which program.
- **Weather and system monitor** in the free space of the full view.
- **Unread badge** for notifications.
- Sits under floating and fullscreen windows.
- Scroll (wheel or touchpad) on sound, media and power tiles.

**Menus** (as tall as what they list)
- App launcher with search and arrow keys, session menu.
- Clipboard history with images; Enter copies and pastes.
- Wi-Fi, Bluetooth, sound, battery and power profiles, calendar, notifications, media, phone.
- Downloads and the download approval prompt, using the
  [Noctalia Download Manager](https://github.com/newcharhuso/noctalia-download-manager).
- Tray: left click runs the app's action, right click opens its menu.

**Lock screen** (Quickshell) with clock, weather and media controls, locking before sleep, with
Noctalia's lock as a fallback. The title and artist of what is playing show while locked.

## Screenshots

| Full | Compact | Downloads | Launcher |
|---|---|---|---|
| ![](screenshots/sidebar-full.png) | ![](screenshots/sidebar-compact.png) | ![](screenshots/menu-downloads.png) | ![](screenshots/menu-launcher.png) |

| Battery | Session | Downloads (compact) |
|---|---|---|
| ![](screenshots/menu-battery.png) | ![](screenshots/menu-session.png) | ![](screenshots/menu-compact-downloads.png) |

## Requirements

Developed on CachyOS with Hyprland 0.57 (Lua config) and Noctalia 5.6.0.

| For | Needed |
|---|---|
| Sidebar | `noctalia`, `hyprland`, `python` (3.11+), `python-dbus`, a JetBrainsMono Nerd Font |
| Menus | `networkmanager`, `bluez-utils`, `libpulse` (`pactl`), `playerctl`, `power-profiles-daemon`, `upower`, `wl-clipboard`, `gtk3` (`gtk-launch`) |
| Privacy indicator | `pipewire` (`pw-dump`), `libpulse` (`pactl`) |
| Optional | Download Manager plugin (Downloads menu, approval prompt, network speeds), `kdeconnect` (phone), a `ppd-noboost` service (CPU boost switch) |
| Lock screen | `quickshell`, `qt6-base`, `qt6-declarative`, `networkmanager-qt`, `wayland`; to build: `cmake`, `ninja` |

## Install

Clone to `~/gitd/hazel`, then:

```sh
cd ~/gitd/hazel

# build the lock screen's QML plugin
cmake -S lock -B lock/build -G Ninja -DCMAKE_BUILD_TYPE=Release
cmake --build lock/build
cmake --install lock/build

# link everything where it is expected
ln -s "$PWD/sidebar" ~/.local/share/noctalia/plugins/hazel-sidebar
ln -s "$PWD/lock" ~/.local/share/hazel-lock
ln -s "$PWD" ~/.local/share/hazel   # the clipboard service runs its script from here
ln -s "$PWD/palette/Hazel.json" ~/.config/noctalia/palettes/Hazel.json

# lock screen and clipboard services
systemctl --user enable --now "$PWD"/systemd/*.service

noctalia msg plugins enable local/hazel-sidebar
noctalia msg config-set theme.custom_palette '"Hazel"'
```

Add the key bindings to `hyprland.lua`:

```lua
dofile(os.getenv("HOME") .. "/gitd/hazel/hypr/hazel.lua")
```

The services start with `hyprland-session.target`; make sure your session starts that target.

### Noctalia settings

| Setting | Why |
|---|---|
| Disable the bar and dock | the sidebar replaces them |
| `shell.clipboard_enabled = false` | Hazel keeps its own clipboard history |
| `shell.screenshot.copy_to_clipboard = false`, `shell.screenshot.pipe_command = "wl-copy --type image/png"` | screenshots still reach the clipboard |
| `lockscreen.lock_before_suspend = false` | `hazel-lock.service` locks before sleep |
| Session actions: lock → `~/.local/share/hazel-lock/lock`, lock and suspend → `… lock --suspend` (use full paths) | lock with Hazel |
| Idle behaviors `lock` and `lock-and-suspend`: `action = "command"`, `command` = `…/hazel-lock/lock` (and `… lock --suspend`), full paths | idle locks with Hazel instead of Noctalia |
| `desktop_widgets.enabled = false` | weather and system stats are in the sidebar |
| `plugin_settings."local/downloads".external_prompt = true` | approval prompt opens in the sidebar |

## Keys

| Keys | Opens |
|---|---|
| `SUPER`, `SUPER+R` | app launcher |
| `SUPER+V` | clipboard |
| `SUPER+Escape` | session menu (`1`–`5` pick an entry; press twice to log out, reboot or shut down) |
| `Enter` / `Tab` / `Escape` in the approval prompt | download / complete folder / later |

## Make it yours

Settings go in `~/.config/hazel/config.json`; everything is optional
(see [`config.example.json`](config.example.json)). Reload the plugin after changing it.

| Key | Meaning | Default |
|---|---|---|
| `pinned` | dock apps, each with its desktop `id` and window `class` | none: running apps only |
| `scale` | size factor per monitor name | from the monitor's height |
| `clock` | `"24"`, `"12"` or `"auto"` | the system locale |

- Day and month names follow the system's date locale (`LC_TIME`); the interface text is English.
- Workspaces shown per monitor follow your Hyprland workspace rules.
- The battery is found automatically. Downloads, phone and CPU boost appear only where the
  Download Manager, KDE Connect or a `ppd-noboost` service is installed.

## Quickshell shell (replacing Noctalia)

`shell/` is Hazel as a shell of its own on Quickshell, without Noctalia:

- the sidebar and its menus: control center, displays, downloads, calendar, session, sound, network, Bluetooth, battery, media, apps,
  clipboard, wallpaper, phone, notifications and tray menus;
- the wallpaper, the notification service with popups and Do Not Disturb, idle locking, screen-off and suspend,
  staying awake, volume and backlight popups, and weather from [Open-Meteo](https://open-meteo.com) for the
  place named in the config.

It needs Quickshell 0.3 or newer, Hyprland with the Lua config, PipeWire and NetworkManager; `cliphist` is not
used (clipboard history comes from `hazel-clipboard.service`).

```sh
shell/hazel                    # the whole shell
shell/hazel preview eDP-1      # sidebar only, beside another shell, on one monitor (use your monitor's name)
shell/hazel menu network       # open or close a menu
```

To start it with Hyprland and move the key bindings over, see `hypr/hazel-shell.lua` (it also binds
`SUPER+D` control center (pulled from the middle of the sidebar), `SUPER+W` wallpaper and `SUPER+0` CPU boost, the last only where `ppd-noboost.service`
exists). Icons are [Tabler](https://tabler.io/icons), MIT, shipped in `shell/fonts/`. Settings are in
`config.example.json`.

Downloads come from the Download Manager's standalone engine, `downloadsd`:
the shell reads its snapshot, sends it `downloads-ctl` commands, edits `~/.config/downloads/config`, and draws
the lists, the approval prompt (with its chime) and the settings itself. Without the engine the menu says so.

The shell is also the session's polkit agent: when a program needs permission, the password prompt opens
from the middle of the sidebar and stays until you answer or cancel it. Set `"polkit": false` in the
config to use another agent instead.

The load card shows memory, the processor and the graphics card. An NVIDIA card beside another one gets
its own row only while something uses it; Hazel does not ask a sleeping card, so it is not woken.

The battery menu can switch to balanced when the charger is pulled and return to your previous profile
when it is plugged in again (off unless you turn it on). Power saver is left as it is.

The shell waits for events instead of asking over and over: `sidebar/privacy.py` listens to the sound
server, Hyprland's screen-capture notices and the camera devices, and brightness changes come from
`udevadm`.

The phone menu shows a KDE Connect device's battery and signal, rings or pings it, sends the clipboard,
text, links and files (the file picker needs `kdialog` or `zenity`), opens its storage (`sshfs`) and
messages, and lists its notifications, which can be cleared or answered. Each control appears only where
the device offers it.

The sidebar, menus and popups are see-through, so the compositor's blur shows behind them; `"opacity"`
in the config sets how solid they are (0.2 to 1).

Right click a program in the dock for its windows (bring here, float, close), a new window, its desktop
actions, pinning, and its tray menu; middle click opens a new window.

The calendar shows events from iCalendar (`.ics`) files: import them from its header (the picker needs
`kdialog` or `zenity`; copies are kept in `~/.local/share/hazel-calendars`), or list files and folders under
`"calendars"` in the config. Nothing is synced; import a newer export to update.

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

The control center holds the switches (Wi-Fi, Bluetooth, VPN, quiet, staying awake, night light,
microphone, power), volume, every screen's brightness and night light, and what is playing.

Brightness uses the backlight of a built-in panel (`brightnessctl`) and DDC/CI on external monitors
(`ddcutil`, optional, with the `i2c-dev` module loaded and access to `/dev/i2c-*`); a screen with neither is
dimmed in software. Night light is set per screen or for all together, by `shell/gamma.py`, which needs
only Python and a compositor with `wlr-gamma-control`; no other night light program should run beside it.
In the sidebar, click the moon to switch it on this screen and scroll to warm it; scroll on the sun for
brightness. `shell/hazel night` toggles it everywhere.

Not replaced: a night light schedule, and theme colours for other programs.

## Layout

| Folder | Contents |
|---|---|
| `sidebar/` | the Noctalia plugin `local/hazel-sidebar` |
| `lock/` | Quickshell lock screen and its QML plugin sources |
| `systemd/` | `hazel-lock`, `hazel-clipboard` user services |
| `palette/` | the Hazel colour palette |
| `hypr/` | key bindings and layer rules |

## Privacy

- Clipboard history is stored **unencrypted** in `~/.local/state/hazel-clipboard`, readable only by
  you. Copies that password managers mark as secret are skipped.
- Recent notifications are kept in `$XDG_RUNTIME_DIR` (in memory, gone at reboot).

## Credits and license

The lock screen, visual design and assets come from pond-interface, Copyright (c) 2026
Butterfly Interaction Inc., under the BSD 3-Clause license (see `LICENSE`). Internal QML module
names (`Pond.*`) and `POND_*` variables are kept from upstream.
