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
    // Where the theme in use keeps its own: per mode ("NieR light", "NieR dark") where it has both, so light and dark
    // can have different pictures. A pick saved for the theme as a whole still counts for a mode without its own.
    readonly property string themeKey: Theme.modes ? Theme.theme + " " + Theme.mode : Theme.theme
    readonly property var themeOwn: themeWallpapers[themeKey] ?? themeWallpapers[Theme.theme] ?? ({})
    // Replaces the theme's own for the mode in use; empty or null for none. A pick saved for both modes stays with
    // the other one.
    function setThemeOwn(map) {
        const all = Object.assign({}, themeWallpapers);
        if (themeKey !== Theme.theme && all[Theme.theme]) {
            const other = Theme.theme + " " + (Theme.mode === "light" ? "dark" : "light");
            all[other] = all[other] ?? all[Theme.theme];
            delete all[Theme.theme];
        }
        if (map && Object.keys(map).length > 0) all[themeKey] = map; else delete all[themeKey];
        themeWallpapers = all;
    }
    // The picture for a monitor: the theme's own if it has one, else the general choice, else the config's.
    function wallpaperFor(output) {
        const own = themeOwn;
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
    property alias phoneQueue: saved.phoneQueue // finished downloads the phone has not heard of, see PhoneReport
    property alias phoneTold: saved.phoneTold // which have been taken note of
    property alias phoneSince: saved.phoneSince // from when on they count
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
            property var phoneQueue: []
            property var phoneTold: []
            property real phoneSince: 0
            property var docked: []
            property var undocked: []
            property string powerSource: ""
            property string powerBefore: ""
            property bool syncNight: false
            property bool syncBrightness: false
        }
    }
    readonly property var earbudsSeen: ({}) // by address, what menus/Earbuds.qml last read; not saved
    // Reads them ahead, while their row is on screen, so that their menu opens with everything in it.
    function peekEarbuds(device) {
        if (peek.running) return;
        peek.address = device.address;
        peek.command = ["/usr/bin/python3", "-I", Quickshell.shellDir + "/earbuds.py", device.address, device.name, "once"];
        peek.running = true;
    }
    Process {
        id: peek
        property string address: ""
        stdout: SplitParser {
            onRead: line => {
                try { const seen = JSON.parse(line); if (!seen.gone) root.earbudsSeen[peek.address] = seen; } catch (e) { console.warn("earbuds: " + e); }
            }
        }
    }
    // Whose settings menus/Earbuds.qml knows: the names Nothing's and CMF's earphones go by.
    function nothingDevice(name) { return /headphone (\(|pro)|clip pro|neckband pro|cmf buds|^ear \(|^nothing ear/i.test(name); }
}
