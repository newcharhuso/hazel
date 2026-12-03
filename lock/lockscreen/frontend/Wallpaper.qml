import QtQuick
import Quickshell
import Quickshell.Io
import Pond.Daylight as Daylight

// The desktop wallpaper (as chosen in the Hazel shell, its config, or Noctalia); the daylight sky if none loads.
Item {
    id: root

    property date now: new Date()
    property real pixelRatio: 1

    FileView {
        id: settings
        path: Quickshell.env("HOME") + "/.local/state/noctalia/settings.toml"
        blockLoading: true
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
    }
    FileView { id: chosen; path: Quickshell.env("HOME") + "/.local/state/hazel/state.json"; blockLoading: true; printErrors: false; watchChanges: true; onFileChanged: reload() }
    FileView { id: config; path: Quickshell.env("HOME") + "/.config/hazel/config.json"; blockLoading: true; printErrors: false; watchChanges: true; onFileChanged: reload() }
    function read(view) { try { return JSON.parse(view.text()); } catch (e) { return {}; } }
    readonly property string file: {
        const own = read(chosen).wallpapers?.["*"] ?? read(config).wallpaper;
        if (own) return own.replace(/^~(?=\/)/, Quickshell.env("HOME"));
        const found = settings.text().match(/^\[wallpaper\.default\]\s*\n\s*path = "([^"\n]+)"/m);
        return found ? found[1] : "";
    }

    Daylight.Sky {
        anchors.fill: parent
        visible: picture.status !== Image.Ready
        live: false
        now: root.now
        pixelRatio: root.pixelRatio
    }
    Image {
        id: picture
        anchors.fill: parent
        source: root.file ? "file://" + root.file.split("/").map(encodeURIComponent).join("/") : ""
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: 2560
        asynchronous: false
    }
    // Keeps the thin grid lines readable over bright pictures.
    Rectangle {
        anchors.fill: parent
        visible: picture.status === Image.Ready
        color: "#40000000"
    }
}
