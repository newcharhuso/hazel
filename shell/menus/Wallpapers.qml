import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Widgets
import qs.core
import qs.widgets

// Pictures from the wallpaper folder: "wallpaperDir" in the config, else the folder of the configured one.
Menu {
    id: menu
    title: "Wallpaper"
    menuWidth: 420
    property var files: []
    property bool everywhere: true
    readonly property string folder: Config.path(Config.values.wallpaperDir
        ?? (Config.values.wallpaper ? Config.values.wallpaper.replace(/\/[^\/]*$/, "") : "~/Pictures/Wallpapers"))
    readonly property string current: Config.path(Store.wallpapers[bar.output] ?? Store.wallpapers["*"] ?? Config.values.wallpaper ?? "")

    function choose(file) {
        const next = everywhere ? {} : Object.assign({}, Store.wallpapers);
        next[everywhere ? "*" : bar.output] = file;
        Store.wallpapers = next;
        Store.save();
    }
    Process {
        running: true
        command: ["find", "-L", menu.folder, "-maxdepth", "2", "-type", "f", "-regextype", "posix-extended", "-iregex", ".*\\.(jpe?g|png|webp)"]
        stdout: StdioCollector { onStreamFinished: menu.files = text.split("\n").filter(f => f).sort() }
    }
    tools: [ IconButton { label: menu.everywhere ? "All monitors" : "This monitor"; onClicked: menu.everywhere = !menu.everywhere } ]

    Label { width: parent.width; visible: menu.files.length === 0; text: "No pictures in " + menu.folder; font.pixelSize: 12; color: Theme.faded; wrapMode: Text.Wrap }
    Grid {
        columns: 2
        spacing: 8
        Repeater {
            model: menu.files.slice(0, 60)
            ClippingRectangle {
                id: tile
                required property string modelData
                width: (menu.view.width - 8) / 2
                height: width * 0.62
                radius: 10
                color: Theme.soft
                border.width: menu.current === modelData ? 2 : 0
                border.color: Theme.primary
                Image {
                    anchors.fill: parent
                    anchors.margins: tile.border.width
                    source: "file://" + encodeURI(tile.modelData).replace(/#/g, "%23").replace(/\?/g, "%3F")
                    sourceSize.width: 400
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: menu.choose(tile.modelData) }
            }
        }
    }
}
