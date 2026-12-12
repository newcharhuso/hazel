import QtQuick
import Quickshell
import Quickshell.Io

// The desktop wallpaper (as chosen in the Hazel shell, its config, or Noctalia); a dusk gradient if none loads.
Item {
    id: root
    property var theme: null // the lock's Theme: a theme can have a wallpaper of its own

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
        const saved = read(chosen), all = saved.themeWallpapers ?? {};
        const mine = all[theme?.wallKey ?? ""] ?? all[theme?.name ?? ""];
        const own = mine?.["*"] ?? saved.wallpapers?.["*"] ?? read(config).wallpaper;
        if (own) return own.replace(/^~(?=\/)/, Quickshell.env("HOME"));
        const found = settings.text().match(/^\[wallpaper\.default\]\s*\n\s*path = "([^"\n]+)"/m);
        return found ? found[1] : "";
    }

    Rectangle {
        anchors.fill: parent
        visible: picture.status !== Image.Ready && root.theme?.nier === true
        color: root.theme?.background ?? "black"
    }
    Rectangle {
        anchors.fill: parent
        visible: picture.status !== Image.Ready && root.theme?.nier !== true
        gradient: Gradient {
            GradientStop { position: 0; color: "#1c1a0c" }
            GradientStop { position: 0.7; color: "#4a2f1d" }
            GradientStop { position: 1; color: "#1c1a0c" }
        }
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
