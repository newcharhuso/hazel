pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The wallpaper folder's pictures and their thumbnails (thumbs.py), made when the shell starts so that the
// picker has them at hand.
Singleton {
    id: root

    // "wallpaperDir" in the config, else the folder of the configured wallpaper.
    readonly property string folder: Config.path(Config.values.wallpaperDir
        ?? (Config.values.wallpaper ? Config.values.wallpaper.replace(/\/[^\/]*$/, "") : "~/Pictures/Wallpapers"))
    property var files: []
    property var thumbs: ({}) // picture -> thumbnail

    property bool again: false // asked for while at work: run once more when that is over
    function refresh() {
        if (worker.running) { again = true; return; }
        worker.command = ["python3", Quickshell.shellDir + "/thumbs.py", folder];
        worker.running = true;
    }
    onFolderChanged: {
        files = [];
        thumbs = ({});
        refresh();
        worker.running = !again; // what it is doing for the old folder is no longer wanted
    }
    Component.onCompleted: refresh()

    Process {
        id: worker
        onExited: if (root.again) { root.again = false; Qt.callLater(root.refresh); }
        stdout: SplitParser {
            onRead: line => {
                if (worker.command[2] !== root.folder) return; // late news of another folder
                let reply;
                try { reply = JSON.parse(line); } catch (e) { return; }
                if (reply.files) {
                    // Only a new list when it differs, so that the tiles are not built again.
                    if (reply.files.join("\n") !== root.files.join("\n")) root.files = reply.files;
                    root.thumbs = reply.thumbs;
                } else root.thumbs = Object.assign({}, root.thumbs, { [reply.file]: reply.thumb });
            }
        }
    }
}
