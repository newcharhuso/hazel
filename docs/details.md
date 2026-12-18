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
- Icons are [Tabler](https://tabler.io/icons), MIT, shipped in `shell/fonts/`; the dot-matrix face of the Nothing theme is [Doto](https://github.com/oliverlalan/Doto), SIL OFL, also there, as is the Apache-2.0 Material Icons font.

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

Steam's and Heroic's game downloads are listed with the others, and counted in the speed on the sidebar, while the
program is running, read from what the two keep on disk (`shell/games.py`). Their files are never changed:
- **Steam** (every library folder): percentage, speed, time left, and queued or paused. If Steam's remote
  debugging is on (an empty `~/.steam/steam/.cef-enable-remote-debugging`, then restart Steam; it listens on
  this computer only, but any program you run could then control Steam), the progress is Steam's own exact figure
  and each row can be paused, resumed or moved up (`shell/steam.py`), checked on every start. Without it the
  progress is estimated from Steam's partial files and the row's button opens Steam's downloads page; the list
  says so once, with a button to dismiss it for good.
- **Heroic**: percentage, speed, time left, and queued or paused, taken from the log its downloader writes (no speed
  is logged by every store's downloader alike; what is missing is left out). To pause, resume, reorder and remove
  from the list, start Heroic with `--remote-debugging-port=8081` (`shell/heroic.py`), for example in a copy of its
  menu entry in `~/.local/share/applications/`. That port also listens on this computer only, but any program you
  run could then control Heroic, and with it your store accounts. Removing keeps the downloaded files.

A finished game moves to the completed list (its button opens the game's folder). `"gameDownloads": false`, or the
switch in Settings → Behaviour, turns this off.

When a download finishes, whichever of these it was, the phone paired through KDE Connect gets a notification naming
it. If the phone is not reachable it is told when it is, in one message for all that waited. `"phoneDownloads": false`,
or its switch in Settings → Behaviour, turns this off.

Notifications offer what their sender does: opening on click, its buttons, and a reply line where it takes
inline replies, both in the popup and afterwards in the notifications menu while the sender keeps it open.

The shell is also the session's polkit agent: when a program needs permission, the password prompt opens
from the middle of the sidebar and stays until you answer or cancel it. Set `"polkit": false` in the
config to use another agent instead.

The load card shows memory, the processor and the graphics card. An NVIDIA card beside another one gets
its own row only while something uses it; Hazel does not ask a sleeping card, so it is not woken.
While a processor is at half load or more, the power it draws is shown in the line that names it (CPU, GPU or NVIDIA). Graphics built into the
processor have no reading of their own: the processor's figure includes them. The processor's power comes from
`/sys/class/powercap`, which many systems let only root read; it is then left out.

The battery menu can switch to balanced when the charger is pulled and return to your previous profile
when it is plugged in again (off unless you turn it on). Power saver is left as it is.

The shell waits for events instead of asking over and over: `shell/privacy.py` listens to the sound
server, Hyprland's screen-capture notices and the camera devices, and brightness changes come from
`udevadm`.

The phone menu shows a KDE Connect device's battery and signal, rings or pings it, sends the clipboard,
text, links and files (through your [file chooser](#file-chooser)), opens its storage (`sshfs`) and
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
actions, pinning, and its tray menu; middle click opens a new window. A program's tray item is also listed in the
tray card; `"trayOfDocked": false` (or the switch in Settings → Layout) keeps it to the dock icon.
Every card also has a slim version (the clock smaller, the calendar shorter, the weather without its forecast, the
load card without bars, the toggles smaller, and so on). When the screen is too short for all the cards, they go
slim to make room: the ones you have not starred first, then the starred ones. In Settings → Layout, the star
keeps a card full, the arrows button keeps it slim always, and the switch turns the automatic slimming off. In
the config, `"layout"` takes `"priority": [...]` and `"slim": [...]` lists of card names, and `"autoSlim": false`.

The calendar shows events from iCalendar (`.ics`) files: import them from its header (with your
[file chooser](#file-chooser); copies are kept in `~/.local/share/hazel-calendars`), or list files and folders under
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

The place is set in the settings menu under Time & places, or from the pin in the forecast: a city searched for
and picked, or Automatic (`"weather": { "auto": true }`), which asks geojs.io where your internet address is, only
while chosen, and keeps the last place while a VPN is up. Precise (`{ "precise": true }`) asks the system's location
service (the `geoclue` and `python-gobject` packages), which places the computer by the Wi-Fi networks around it,
sent to BeaconDB; the service is held only while it checks, unless "Keep the location service on" (`"keepOn": true`)
is set. The position is rounded to about a kilometre before it goes to Open-Meteo and, for the district's name, to
OpenStreetMap.

Click the weather card (or `shell/hazel menu weather`) for the forecast in full: what it feels like, wind,
humidity, sunrise and sunset, the next 24 hours and the week, with the chance of rain. It says when it was last
updated, and when that failed.

Right click the desktop to add a widget or change the wallpaper. The **Phone** widget is the sidebar's KDE Connect menu on the desktop (battery, actions, the phone's
notifications and replies), moved and resized like the others, and hidden once no phone has been reachable for ten seconds; the text messages open in the sidebar. A **sticky note** is a Markdown file, new ones in
`~/Documents/Notes` (`"notesDir"` in the config), shown formatted and written as plain text (pictures show as links,
so that opening a note fetches nothing): click to write (`Esc` or a click elsewhere is
done) and it saves as you type. Its folder button opens another `.md` or `.txt` file, `Ctrl`+wheel changes the text
size, and the cross takes it off the desktop but keeps the file, unless nothing was written in it. If the file is
changed elsewhere while you are writing, it is left as it is and your text goes to a file beside it. Notes are moved
and resized like the table. A **table** widget shows a `.csv`, `.tsv` or Excel
(`.xlsx`, `.xlsm`) file you pick: drag its title bar to move it, its right edge, bottom edge or any corner to resize it; the wheel scrolls,
`Shift`+wheel scrolls sideways, `Ctrl`+wheel or the buttons zoom. The first row is taken as the headings, the file is
read again when it changes, and very large files are shown only in part, which the title says. They make way while a window is tiled on their screen's workspace. Widgets stay where you
left them, under your windows; the cross removes one without touching the file.
Their blur comes from a layer rule in `hypr/hazel-shell.lua`.

Text too long for its column is cut off: click the row to open it and see all of it, click again to close it.

Boolean cells are tickboxes: a click on the box ticks or unticks it and saves. In a CSV file those are the cells that
read exactly `TRUE` or `FALSE`; in an Excel file only true boolean cells, and a formula's answer cannot be clicked.

Double click a cell to edit it (`Enter` saves, `Tab` saves and goes on, `Esc` leaves it as it was); right click for
inserting and deleting rows and columns. A change is saved to the file at once, rewriting only the rows it touches,
and the undo button takes changes back until you log out. It is refused, with the reason shown, if the file was
changed elsewhere meanwhile, is read only or larger than 20 MB, or the cell holds several lines. In a CSV file,
formulas are plain text.

Excel files have tabs for their sheets and show formulas' results; editing a formula cell edits the formula, and
typing `TRUE`, `FALSE`, a number or `=…` stores it as such. Only the edited cell is rewritten, so formatting is left
as it was (though not shown here). Where there are formulas, LibreOffice calculates a temporary copy, with no network
and macros off, and the results are put back into your file; without it, the change is saved and you are told the
formulas were not recalculated. Rows and columns are added or removed in a spreadsheet program, and cells whose
formula is shared with others are edited there too.

The battery menu can limit charging where the hardware offers a long-life mode or a charge threshold;
changing it asks for your password.

The launcher shows pinned applications first, then the rest by how often you start them, from the launcher or the
dock. Settings, under Behaviour, can order them by name instead (`"launcherSort": "name"`), leave pinned ones in
their place (`"launcherPins": false`) and start the counting afresh. Right click, or `Ctrl+P`, pins and unpins.
Shortcuts on the desktop are listed too, if they are executable and not the same file name, name or command as an
application already there.

On monitors at about 100% scale the shell draws at twice the size and shrinks the result, which smooths
small text and icons; `"supersample": false` turns that off.

CPU boost needs a small root service, in `system/ppd-noboost/` (`pkexec sh system/ppd-noboost/install.sh`).
It keeps boost off per core while power profiles stay switchable, which on `amd_pstate` requires the
system-wide boost switch to stay on; the service puts it back if something turns it off.

Where the `mullvad` command exists, the network menu also shows it as a card that opens when clicked: connect,
disconnect, reconnect, choose a country or city, connect at startup and block traffic without it. A shield on the
network button shows its state, so the Mullvad window isn't needed.

Other VPNs get a row each there, to connect and disconnect: the VPN and WireGuard connections of NetworkManager
(OpenVPN, WireGuard, OpenConnect and anything else it has a plugin for), Tailscale, Cloudflare WARP, NordVPN and
Private Internet Access. A password must already be saved with the connection, and Tailscale needs you set as its
operator (`sudo tailscale set --operator=$USER`). Tunnels only `wg-quick` or a program's own window can start are
not listed. WARP first shows an "Accept terms" button, which accepts Cloudflare's terms and registers the computer.
The control center's VPN button takes down what is up, or connects the one last used. "Add a VPN" takes a WireGuard
or OpenVPN file (added switched off), or, with NetworkManager's OpenConnect plugin, the address of a work or
university server; connecting that one asks the server's questions (group, name, password, one-time code) in its
row. Nothing typed there is saved. Servers that sign in through a web page or with a certificate are not supported.
The bin on a NetworkManager row removes the connection.

Brightness uses the backlight of a built-in panel (`brightnessctl`) and DDC/CI on external monitors
(`ddcutil`, optional, with the `i2c-dev` module loaded and access to `/dev/i2c-*`); a screen with neither is
dimmed in software. Night light is set per screen or for all together, by `shell/gamma.py`, which needs
only Python and a compositor with `wlr-gamma-control`; no other night light program should run beside it.
In the sidebar, click the moon to switch it on this screen and scroll to warm it; scroll on the sun for
brightness. `shell/hazel night` toggles it everywhere. There is no night light schedule.

## File chooser

Where Hazel asks for a file, it asks the desktop's file chooser portal, so the chooser you set for `FileChooser` in
`~/.config/xdg-desktop-portal/` is the one that opens (this needs `python-gobject`). Without a portal it uses `zenity`
or `kdialog`.

## Google Sheets

A table widget can show a Google Sheet: right click the desktop, **Add widget**, **Google Sheet**. Hazel signs in as a
*service account*, which has an email address of its own and sees only the sheets you share with it. Once, in
[Google Cloud Console](https://console.cloud.google.com/) (free, no billing needed):

1. Make a project, and under **APIs & Services → Library** enable the **Google Sheets API** and the **Google Drive API**.
2. Under **IAM & Admin → Service Accounts**, create a service account. It needs no roles.
3. Open it, **Keys → Add key → Create new key → JSON**, and choose the downloaded file in the widget.
4. Delete the download. Hazel keeps its own copy in `~/.local/state/hazel/google-key.json`, readable only by you.

Then **Share** a sheet with the address the widget shows, as *Editor* to change it or *Viewer* to only look, and click
it in the widget (or, if it is not listed, press **Add from link** and paste its address from the browser). Ticking a box or editing a cell writes that one cell, as if typed into Sheets, leaving formatting and
other formulas alone; undo puts the cell back. Changes made in Google show up within half a minute, every five seconds while
the pointer is on the table, or at once with the reload button. A change is refused if the cell no longer holds what you saw. Rows and columns are added in Google
Sheets, and an Excel file kept in Drive has to be saved as a Google Sheet first. Some work or school accounts do not
allow sharing outside the organisation.

Whoever has the key can open whatever is shared with that address. If it may have leaked, delete the key in Google
Cloud. **Remove key** in the widget only deletes Hazel's copy.

## Commands and themes

The sidebar has four looks, picked in Settings → Look or with `"theme": "Hazel"`, `"Nothing"`, `"NieR"` or
`"Phantom"` in the config: each is a file in `palette/`. **Phantom** takes after Persona 5's menus: red, black and
white, crooked slabs with a white edge, a hard red shadow and a corner of halftone dots, headings and the clock cut
out letter by letter, a red slash under the chosen row, stars for bullets and for today, leaning bars, and heavy
italic type. Like NieR it keeps its own corners, solidity and highlight. A menu that grows out of a card stays
square, with the same shadow. **NieR** takes after NieR:Automata's menus, in a light (ink on paper) and a dark
mode (Settings → Look, or `"themeMode": "light"` or `"dark"`): square panels with a fine grid, double rules and hard
shadows, spaced capital headings, rows and buttons that turn over when pointed at, block bars, and its own font. It
keeps its own corners, solidity and highlight, so those settings do not reach it (Phantom too). The lock screen, kitty and tmux (below)
follow its mode. Nothing follows its newer translucent design: black and white glass (the compositor's blur
shows through) with a light edge and sheen, its red as a highlight, more rounded,
with the clock, calendar title and temperatures in a dot-matrix face, weather pictures and bars drawn as dots
(`shell/DotIcons.js`), Material icons like Nothing's own Quick Settings (`shell/MaterialIcons.js`; `"solidIcons": true` or false
sets them for any theme, Settings → Look), round outlined toggles, pill
buttons, a faint dot grid on the cards and red for the active workspace. A palette may carry a
`"style"` with its own default `radius` and `opacity`, and `"dots": true` for that look; your own settings still
win. `"dotGrid": true` (Settings → Look) adds a faint notebook grid of dots on the cards and desktop widgets, in any theme. The lock
screen follows the theme too (colours, clock face, cards, and the theme's own wallpaper); it reads the palette from
`~/.local/share/hazel/palette/`, so it stays Hazel's if the palette is not there. Boot screens keep Hazel's colours.
`"activateLinux": true` (Settings → Look) puts a joke "Activate Linux" watermark in the bottom right corner of every
screen's desktop, under windows; clicks go through it.
"Windows follow the theme" (Settings → Look, `"windowTheme": true`) gives windows the theme's border colours,
NieR's and Phantom's square corners, wider gaps and shadow (NieR's soft and dark, Phantom's hard and red), and in
every theme lines the windows' top and bottom up with the sidebar's cards. The sidebar writes this to
`~/.local/state/hazel/hyprland.lua`, which `hypr/hazel-shell.lua` loads, so it lasts over a reload or a restart of
Hyprland; your Hyprland config is not changed, and settings in it below Hazel's line win over the theme. Going to
Hazel or Nothing, or switching it off, reloads Hyprland to bring your own values back, which drops anything set on
the running Hyprland by hand.

The lock screen's password cells show four shapes for each theme. For your own, put `0.svg` to `3.svg` in
`~/.config/hazel/shapes/<theme>/` (`Hazel`, `Nothing`, `NieR` or `Phantom`): 80 x 80, with the drawing in the middle.

**Nothing and CMF earphones.** Once they are connected, right-click their row in the Bluetooth menu (or press the
button on it) for what the Nothing and CMF apps set: battery, noise control, equaliser, bass boost, spatial audio,
audio codec, dual connection, pinch and button controls, ringing them to find them and the ear tip fit test. Each
model shows only what it has and answers to. There are no firmware updates or hearing-test profiles. Tried on the Ear (a)
only; the other models follow what the community projects [ear (web)](https://github.com/radiance-project/ear-web)
and [Something X](https://pypi.org/project/something-x) found.

A theme can have its own wallpaper: in the wallpaper picker, turn on "For <theme>" before choosing
(`themeWallpapers` in `state.json`). NieR keeps one for light and one for dark ("For NieR light", "For NieR dark");
a pick made for NieR as a whole counts for both until one gets its own. The picker also has Settings → Look's theme buttons (and Light/Dark for NieR),
so the theme can be changed from there. The lock screen uses it for all monitors, as it
uses one picture for all.

Once installed:

```sh
shell/hazel                    # the whole shell
shell/hazel preview <monitor>  # sidebar only, beside another sidebar
shell/hazel menu network       # open or close a menu
shell/hazel dnd                # also: caffeine, night, boost
```

Terminals can match the bar: add `include ~/.local/share/hazel/palette/kitty.conf` at the end of
`kitty.conf`, and `source-file ~/.local/share/hazel/palette/tmux.conf` to `tmux.conf` before tpm runs.
To have them follow the theme instead (Settings → Look, "Terminals follow the theme", or `"terminalTheme": true`), include
`~/.local/state/hazel/kitty.conf` in place of kitty's file, and add `source-file -q ~/.local/state/hazel/tmux.conf`
after tmux's (still before tpm). The shell writes both for the theme and mode in use (`shell/kitty.py`,
`shell/tmux.py`) whenever they change, sends kitty a reload signal, and has a running tmux source its file and run
tpm again, so plugins fill in the status line. kitty's file makes NieR and Phantom solid and leaves other themes'
opacity to kitty.conf: put your own `background_opacity` before the include, and add `dynamic_background_opacity yes`
so the change reaches windows that are already open. `shell/greet.sh` draws an opening view for the theme in use (a soft box
for Hazel, the time in dots for Nothing, a system report for NieR, cut-out letters for Phantom) with live uptime,
kernel and memory: call it from `.zshrc` with `sh ~/.local/share/hazel/shell/greet.sh`. `shell/hazel.zsh-theme` is an oh-my-zsh prompt that does the
same (link it into `~/.oh-my-zsh/custom/themes/` and set `ZSH_THEME="hazel"`); open terminals pick up a theme change at
their next prompt. With "Terminals follow the theme" on, `shell/nvim.py` also writes a Neovim colour scheme
from the same colours to `~/.local/state/hazel/nvim/colors/hazel.lua` and sends open Neovims `SIGUSR1`. To use it, add
that folder to the runtimepath, `:colorscheme hazel`, and reload on `autocmd Signal SIGUSR1 colorscheme hazel`. The lock screen needs nothing: it reads the theme as it changes.

For [Luciole](https://github.com/noctalia-dev/luciole), copy `palette/luciole-colors.toml` to
`~/.config/luciole/colors.toml`. For Helium or another Chromium browser, open its extensions page, turn on
developer mode and use "Load unpacked" on `palette/helium`.

## Privacy

- The [Google Sheets](#google-sheets) key is in `~/.local/state/hazel/google-key.json`, readable only by you and not
  encrypted. What a table widget shows of a sheet is fetched from Google and not saved, except the earlier value of a
  cell you change, kept for undo until logout.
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

## Window switcher

Super+Tab (`hypr/hazel-shell.lua`) opens a strip of windows, the one used last first: Tab steps on, Shift+Tab back,
letting go of Super picks the window (tapping Super alone still opens the launcher), and Escape, Return, the arrow keys and the mouse also work. It lists the windows of
every workspace and monitor, with their workspace; `"switcherAll": false` limits it to the workspace you are on, and
`"switcherPreview": true` shows a picture of each window (taken as the strip opens; Hyprland may have none to give
for a window on another workspace, which then shows its icon). `"switcher": false` turns it off. The binds are Hyprland's, so a Hyprland reload is needed once to pick them up.

## Touchpad edge gestures

`"edgeGestures": true` (or its switch in Settings → Behaviour) reads the touchpad (`shell/edgepad.py`): slide a finger
along the left edge for volume (a tap there mutes), along the right edge for brightness, along the bottom edge to
pick a window in the switcher, which switches when the finger lifts, and swipe along the top edge to skip to the
next or previous track (the popup then names it); a tap on the top edge plays or pauses, a tap on the left edge mutes. The popups are the usual ones.

It reads the touchpad's `/dev/input/event*` file, so the user needs read access to it. Many systems give it to the
logged-in user already; where not, the `input` group does (`sudo usermod -aG input $USER`, then log in again), with the
cost that every program you run can then read the keyboard too. The settings page says when it cannot read it. The
events are still read as the kernel gives them. Hyprland is told to leave the touchpad out while a gesture goes on, so
the pointer stays put: from the first touch on the left and right edges, and on the top and bottom edges, which hold
the pad's buttons, once the finger has moved a little, so that pressing there still clicks. The touchpad is given back
when the finger lifts, and whenever the helper stops. This switches the device's `enabled` setting through Hyprland, so a
`hl.device` block of your own for the touchpad is replaced for that moment.
