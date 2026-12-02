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
- **App dock** (pinned and running), **per-monitor workspace indicator**, clock, media, tray.
- **Weather and system monitor** in the free space of the full view.
- **Unread badge** for notifications.
- Sits under floating and fullscreen windows.
- Scroll (wheel or touchpad) on sound, media and power tiles.

**Menus**
- App launcher with search and arrow keys, session menu.
- Clipboard history with images; Enter copies and pastes.
- Wi-Fi, Bluetooth, sound, battery and power profiles, calendar, notifications, media, phone.
- Downloads and the download approval prompt, using the
  [Noctalia Download Manager](https://github.com/newcharhuso/noctalia-download-manager).
- Tray: left click runs the app's action, right click opens its menu.

**Lock screen** (Quickshell), locking before sleep, with Noctalia's lock as a fallback.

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
| `SUPER+Escape` | session menu |
| `Enter` / `Tab` / `Escape` in the approval prompt | download / complete folder / later |

## Make it yours

- Pinned apps: `PINNED` in `sidebar/service.luau`.
- Per-monitor size: `OVERRIDE` in `sidebar/service.luau` (set for an `HDMI-A-1` monitor).
- Workspaces shown per monitor follow your Hyprland workspace rules.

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
