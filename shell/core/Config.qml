pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The user's own choices, all optional: ~/.config/hazel/config.json (see config.example.json), and over it
// what was chosen in the settings menu, kept apart in settings.json so that the file stays as written.
Singleton {
    id: root

    property var file: ({})   // config.json
    property var chosen: ({}) // settings.json
    readonly property var values: Object.assign({}, file, chosen)
    property bool fileRead: false
    property bool chosenRead: false
    readonly property bool loaded: fileRead && chosenRead
    property string failure: "" // why the settings could not be saved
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
    // The command that locks the screen. Where there is none, as with the lock screen not installed, that is
    // said instead of nothing happening.
    function locking(...args) {
        return ["sh", "-c", 'command -v "$0" >/dev/null 2>&1 || exec notify-send -u critical -a Hazel '
            + '"The screen was not locked" "There is no lock screen at $0"; exec "$0" "$@"', lock, ...args];
    }
    function time(date) {
        return hour24 ? Qt.formatTime(date, "HH:mm") : Qt.formatTime(date, "h:mm AP").split(" ")[0];
    }
    function date(date, format) {
        return date.toLocaleDateString(Qt.locale(), format);
    }

    function set(key, value) {
        chosen = Object.assign({}, chosen, { [key]: value });
        saving.restart();
    }
    // Back to what the config file says, or the default.
    function unset(key) {
        const next = Object.assign({}, chosen);
        delete next[key];
        chosen = next;
        saving.restart();
    }
    function reset() { chosen = ({}); saving.restart(); }
    function parse(text) {
        const found = JSON.parse(text);
        if (!found || typeof found !== "object" || Array.isArray(found)) throw new Error("not an object");
        return found;
    }

    Timer { id: saving; interval: 300; onTriggered: settings.setText(JSON.stringify(root.chosen, null, 2) + "\n") }
    FileView {
        id: settings
        path: root.stateDir + "/settings.json"
        // read before anything is drawn, or the sidebar shows Hazel's theme first
        blockLoading: true
        Component.onCompleted: waitForJob()
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            if (!saving.running) {
                try { root.chosen = root.parse(text()); }
                catch (e) { console.warn("Hazel settings:", e); }
            }
            root.chosenRead = true;
        }
        onLoadFailed: root.chosenRead = true
        onSaved: root.failure = ""
        onSaveFailed: root.failure = "The settings could not be saved."
    }
    FileView {
        path: root.home + "/.config/hazel/config.json"
        blockLoading: true
        Component.onCompleted: waitForJob()
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try { root.file = root.parse(text()); }
            catch (e) { console.warn("Hazel config:", e); }
            root.fileRead = true;
        }
        onLoadFailed: root.fileRead = true
    }
}
