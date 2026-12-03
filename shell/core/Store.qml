pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// What the shell remembers between runs: Do Not Disturb, the chosen wallpaper.
Singleton {
    id: root

    property alias dnd: saved.dnd
    property alias wallpapers: saved.wallpapers // monitor name, or "*" for all, to image path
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
        }
    }
}
