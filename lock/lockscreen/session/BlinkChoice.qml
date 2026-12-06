import QtQuick
import Quickshell
import Quickshell.Io

// How the password cells blink once restart or shut down is chosen: "lockBlinks" and "lockBlinkColor" in Hazel's
// config.json, or over them what was picked in the sidebar's settings.
Scope {
    id: root

    property var file: ({})
    property var chosen: ({})
    readonly property var values: Object.assign({}, file, chosen)
    readonly property int blinks: Number.isInteger(values.lockBlinks) ? Math.max(0, Math.min(5, values.lockBlinks)) : 2
    readonly property color colour: /^#[0-9a-f]{6}$/i.test(values.lockBlinkColor) ? values.lockBlinkColor : "#cba6f7"
    readonly property string home: Quickshell.env("HOME")

    function parse(text) {
        try { return JSON.parse(text) ?? {}; }
        catch (e) { console.warn("Hazel config:", e); return {}; }
    }
    FileView {
        path: root.home + "/.config/hazel/config.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.file = root.parse(text())
        onLoadFailed: root.file = ({})
    }
    FileView {
        path: (Quickshell.env("XDG_STATE_HOME") || root.home + "/.local/state") + "/hazel/settings.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.chosen = root.parse(text())
        onLoadFailed: root.chosen = ({})
    }
}
