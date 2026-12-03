pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The user's own choices, all optional: ~/.config/hazel/config.json (see config.example.json).
Singleton {
    id: root

    property var values: ({})
    property bool loaded: false
    readonly property var pinned: values.pinned ?? []
    readonly property var scale: values.scale ?? ({})
    readonly property bool localeHour24: !/a/i.test(Qt.locale().timeFormat(Locale.ShortFormat))
    readonly property bool hour24: values.clock === "24" || (values.clock !== "12" && localeHour24)
    readonly property string home: Quickshell.env("HOME")
    readonly property string runtime: Quickshell.env("XDG_RUNTIME_DIR")
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || home + "/.local/state") + "/hazel"
    readonly property string cacheDir: (Quickshell.env("XDG_CACHE_HOME") || home + "/.cache") + "/hazel"
    // A preview runs beside another shell, so it leaves wallpaper, notifications and idle handling to that one.
    readonly property bool standalone: !Quickshell.env("HAZEL_PREVIEW")
    readonly property string lock: path(values.lockCommand ?? "~/.local/share/hazel-lock/lock")

    // Small text and icons look coarse on a monitor with few pixels per point, so there they are drawn at twice
    // the size and shrunk. "supersample": false turns that off.
    function supersample(screen) { return values.supersample !== false && (screen?.devicePixelRatio ?? 2) < 1.25; }

    function path(p) { return String(p ?? "").replace(/^~(?=\/|$)/, home); }
    function time(date) {
        return hour24 ? Qt.formatTime(date, "HH:mm") : Qt.formatTime(date, "h:mm AP").split(" ")[0];
    }
    function date(date, format) {
        return date.toLocaleDateString(Qt.locale(), format);
    }

    FileView {
        path: root.home + "/.config/hazel/config.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try { root.values = JSON.parse(text()); }
            catch (e) { console.warn("Hazel config:", e); }
            root.loaded = true;
        }
        onLoadFailed: root.loaded = true
    }
}
