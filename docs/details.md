# Details

[Back to the README](../README.md)

## Settings

![The settings taking the control center's place](../media/settings.webp)

The **settings menu** (the gear in the control center, where it takes the whole panel, or on its own with
`shell/hazel menu settings`) covers the sidebar's
width, screen edge and cards (order, top or bottom, hidden), its looks (solidness, corners, highlight colour,
font, size per screen), clock, calendars and weather, and idle, volume and notification behaviour. What is chosen
there is saved in `~/.local/state/hazel/settings.json` and wins over the config file, which is not rewritten;
one button resets it. The lock screen takes its blink settings from there too, but its clock from the config file only.

In the config file, settings go in `~/.config/hazel/config.json`; everything is optional
(see [`config.example.json`](../config.example.json)).

- Day and month names follow the system's date locale (`LC_TIME`); the interface text is English. The calendar's
  week starts as the locale says, or on the day named in `"weekStart"`; a day picked at the bottom of the
  calendar menu overrides both.
- Workspaces shown per monitor follow your Hyprland workspace rules.
- Icons are [Tabler](https://tabler.io/icons), MIT, shipped in `shell/fonts/`.

## Volume

Past 100% the volume bars turn red. A step reaching 100%, from the keys, the wheel or anything else, stops
there first: press again to go on, up to your key binding's limit. A key held down stays at 100%.

When the sound moves to another output, the popup names it and shows its volume.

## When idle

Every screen dims after 4 minutes, the computer locks after 5, the screens turn off after 6, and suspend is
off. Each time, and how far the screens dim, is adjusted in the Displays menu; `"idle"` in the config sets the
starting values (seconds, 0 for never). Dimming is laid over the picture on built-in and external screens
alike, so your brightness settings stay as they are, and any input lifts it. Keep awake and playing video hold
all of it off.

## How things behave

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

Its **Messages** button lists the phone's text messages (SMS and MMS; other chat apps are not part of this), opens
a conversation and answers it. The search line finds conversations and contacts by name or number, and a contact or
a typed number starts a new one. Names come from the contacts KDE Connect syncs. Messages are read from KDE Connect
only while that page is open and Hazel stores none of them. An answer that the phone does not show back is marked
as unconfirmed. Attachments and new groups are left to KDE Connect's own window, behind the button in the corner.

The sidebar, menus and popups are see-through, so the compositor's blur shows behind them; `"opacity"`
in the config sets how solid they are (0.2 to 1).

In the narrow sidebar open applications stand first in the dock, which scrolls when the screen is too short for
it all.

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

Each calendar in the menu, followed, linked or imported, has a square button that fills the days it has events on in
blue; it is off until you turn it on, and goes before the colours below.

Days with a holiday are tinted pink and days with a birthday lime, recognised by an event's categories or title
(English, German and Turkish words). `"calendarKinds"` in the config adds your own, checked first: a list of
`{ "match": "exam|prüfung", "color": "#cba6f7" }`, where `match` is a regular expression.

On the lock screen, restarting and shutting down need the password: the button only chooses, the password cells
blink purple in a wave from the centre, twice, and the password entered next does it without unlocking. How often
(`lockBlinks`, 0 to 5) and in what colour (`lockBlinkColor`, `#rrggbb`) can be set in the settings menu under
Behaviour or in the config file. `Esc`, the same button again or half a minute untouched takes the choice back. The
computer's own power button and the unlocked session menu are not affected.

The battery menu can limit charging where the hardware offers a long-life mode or a charge threshold;
changing it asks for your password.

The launcher shows pinned applications first, then the rest by how often you start them, from the launcher or the
dock. Settings, under Behaviour, can order them by name instead (`"launcherSort": "name"`), leave pinned ones in
their place (`"launcherPins": false`) and start the counting afresh. Right click, or `Ctrl+P`, pins and unpins.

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

## Commands and themes

Once installed:

```sh
shell/hazel                    # the whole shell
shell/hazel preview <monitor>  # sidebar only, beside another sidebar
shell/hazel menu network       # open or close a menu
shell/hazel dnd                # also: caffeine, night, boost
```

Terminals can match the bar: add `include ~/.local/share/hazel/palette/kitty.conf` at the end of
`kitty.conf`, and `source-file ~/.local/share/hazel/palette/tmux.conf` to `tmux.conf` before tpm runs.

For [Luciole](https://github.com/noctalia-dev/luciole), copy `palette/luciole-colors.toml` to
`~/.config/luciole/colors.toml`. For Helium or another Chromium browser, open its extensions page, turn on
developer mode and use "Load unpacked" on `palette/helium`.

## Privacy

- A followed calendar's address gives anyone who has it read access to that calendar. Hazel keeps it, with
  the fetched copy, in `~/.local/share/hazel-calendars/subscribed`, readable only by you and not encrypted.
  Copying it also puts it in the clipboard history; remove it there.
- Clipboard history is stored **unencrypted** in `~/.local/state/hazel-clipboard`, readable only by
  you. Copies that password managers mark as secret are skipped.
- The title, artist and cover of what is playing show on the lock screen. The lock screen itself makes no
  network requests: where a player only gives a web address, the shell fetches the cover and keeps just the
  current one in `~/.cache/hazel/art`.

## Layout of the repository

| Folder | Contents |
|---|---|
| `shell/` | the Quickshell shell |
| `lock/` | the lock screen and its QML plugin sources |
| `systemd/` | `hazel-lock`, `hazel-clipboard` user services |
| `system/` | the optional `ppd-noboost` root service |
| `system/boot/` | the optional boot menu, splash and handover |
| `media/` | screenshots and the demo video |
| `docs/` | these pages |
| `palette/` | the Hazel colour palette |
| `hypr/` | key bindings and autostart |
| `install.sh` | try, check, install and uninstall |
