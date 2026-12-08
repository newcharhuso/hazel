import QtQuick
import Quickshell.Widgets
import qs.core
import qs.widgets

// Pictures from the wallpaper folder (see core/Thumbs), shown by their thumbnails.
Menu {
    id: menu
    title: "Wallpaper"
    menuWidth: 420
    readonly property var files: Thumbs.files
    property bool everywhere: true
    readonly property string current: Config.path(Store.wallpapers[bar.output] ?? Store.wallpapers["*"] ?? Config.values.wallpaper ?? "")

    function choose(file) {
        const next = everywhere ? {} : Object.assign({}, Store.wallpapers);
        next[everywhere ? "*" : bar.output] = file;
        Store.wallpapers = next;
        Store.save();
    }
    Component.onCompleted: Thumbs.refresh()
    tools: [ IconButton { label: menu.everywhere ? "All monitors" : "This monitor"; onClicked: menu.everywhere = !menu.everywhere } ]

    Label { width: parent.width; visible: menu.files.length === 0; text: "No pictures in " + Thumbs.folder; font.pixelSize: 12; color: Theme.faded; wrapMode: Text.Wrap }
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
                    readonly property string small: Thumbs.thumbs[tile.modelData] ?? ""
                    source: small ? "file://" + encodeURI(small).replace(/#/g, "%23").replace(/\?/g, "%3F") : ""
                    sourceSize.width: 480
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: menu.choose(tile.modelData) }
            }
        }
    }
}
