pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// What the shell remembers between runs: Do Not Disturb, the chosen wallpaper, night light.
Singleton {
    id: root

    property alias dnd: saved.dnd
    property alias wallpapers: saved.wallpapers // monitor name, or "*" for all, to image path
    property alias themeWallpapers: saved.themeWallpapers // theme name to the same kind of map; wins while that theme is on
    // The picture for a monitor: the theme's own if it has one, else the general choice, else the config's.
    function wallpaperFor(output) {
        const own = themeWallpapers[Theme.theme] ?? {};
        return Config.path(own[output] ?? own["*"] ?? wallpapers[output] ?? wallpapers["*"] ?? Config.values.wallpaper ?? "");
    }
    property alias night: saved.night // monitor name to { on, temp }
    property alias dim: saved.dim // monitor name to software brightness
    property alias pins: saved.pins // applications pinned in the launcher, by desktop id
    property alias docked: saved.docked // programs pinned from the dock, as { id, class }
    property alias undocked: saved.undocked // classes of the config's pins that were unpinned there
    property alias launches: saved.launches // desktop id to how often it was started
    property alias spot: saved.spot // where the automatic weather last found the connection
    property alias widgets: saved.widgets // on the desktop, see Desk
    property alias gameDone: saved.gameDone // Steam and Heroic downloads that finished, see Games
    property alias steamPortTold: saved.steamPortTold // the one-time word about Steam's debug port, see Games
    property alias vpn: saved.vpn // the VPN last connected from here, besides Mullvad
    property alias autoProfile: saved.autoProfile // switch power profiles with the charger
    property alias calendarCombine: saved.calendarCombine // show same title and time as one, rooms together
    property alias calendarWeekStart: saved.calendarWeekStart // a day's name; empty: as the config or locale says
    property alias calendarFilled: saved.calendarFilled // calendar files whose days are filled with colour
    property alias idle: saved.idle // idle times and dim level chosen in the Displays menu
    property alias powerSource: saved.powerSource // the source that was last acted on
    property alias powerBefore: saved.powerBefore // the profile to return to on the charger
    property alias syncNight: saved.syncNight
    property alias syncBrightness: saved.syncBrightness
    property alias windowsOwn: saved.windowsOwn // Hyprland's corners and shadow as the user had them, while a theme's are on
    property bool ready: false

    function save() { if (ready) file.writeAdapter(); }

    Process {
        running: true
        command: ["mkdir", "-p", "-m", "700", Config.stateDir, Config.cacheDir]
        onExited: file.path = Config.stateDir + "/state.json"
    }
    FileView {
        id: file
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.ready = true
        onLoadFailed: root.ready = path !== ""
        adapter: JsonAdapter {
            id: saved
            property bool dnd: false
            property var wallpapers: ({})
            property var themeWallpapers: ({})
            property var night: ({})
            property var dim: ({})
            property bool autoProfile: false
            property bool calendarCombine: false
            property string calendarWeekStart: ""
            property var calendarFilled: []
            property var idle: ({})
            property var pins: []
            property var launches: ({})
            property var spot: null
            property string vpn: ""
            property var widgets: []
            property var gameDone: []
            property bool steamPortTold: false
            property var docked: []
            property var undocked: []
            property string powerSource: ""
            property string powerBefore: ""
            property bool syncNight: false
            property bool syncBrightness: false
            property var windowsOwn: null
        }
    }
}
