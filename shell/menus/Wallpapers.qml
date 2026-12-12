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
    // On: the pick belongs to the theme in use and comes back with it. Off: it is the general choice, and it
    // replaces this theme's own for the same monitors.
    property bool forTheme: false
    readonly property var own: Store.themeWallpapers[Theme.theme] ?? {}
    readonly property bool hasOwn: Object.keys(own).length > 0
    readonly property string current: Store.wallpaperFor(bar.output)

    function choose(file) {
        const key = everywhere ? "*" : bar.output;
        if (forTheme) {
            const mine = everywhere ? {} : Object.assign({}, own);
            mine[key] = file;
            const all = Object.assign({}, Store.themeWallpapers);
            all[Theme.theme] = mine;
            Store.themeWallpapers = all;
        } else {
            const next = everywhere ? {} : Object.assign({}, Store.wallpapers);
            next[key] = file;
            Store.wallpapers = next;
            if (hasOwn) { // the theme's own would hide this pick
                const all = Object.assign({}, Store.themeWallpapers);
                const mine = everywhere ? {} : Object.assign({}, own);
                delete mine[key];
                if (everywhere || Object.keys(mine).length === 0) delete all[Theme.theme]; else all[Theme.theme] = mine;
                Store.themeWallpapers = all;
            }
        }
        Store.save();
    }
    function forgetOwn() {
        const all = Object.assign({}, Store.themeWallpapers);
        delete all[Theme.theme];
        Store.themeWallpapers = all;
        Store.save();
    }
    Component.onCompleted: Thumbs.refresh()
    tools: [
        IconButton { label: menu.forTheme ? "For " + Theme.theme : "Any theme"; prominent: menu.forTheme; onClicked: menu.forTheme = !menu.forTheme },
        IconButton { label: menu.everywhere ? "All monitors" : "This monitor"; onClicked: menu.everywhere = !menu.everywhere }
    ]
    Row {
        visible: menu.hasOwn
        spacing: 8
        Label { anchors.verticalCenter: parent.verticalCenter; text: Theme.theme + " has its own wallpaper."; font.pixelSize: 12; color: Theme.faded }
        IconButton { outline: true; height: 24; label: "Use the general one"; onClicked: menu.forgetOwn() }
    }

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
                radius: Theme.round(10)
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
