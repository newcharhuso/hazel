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
    // On: the pick belongs to the theme in use (and its light or dark mode) and comes back with it. Off: it is the
    // general choice, and it replaces this theme's own for the same monitors.
    property bool forTheme: false
    readonly property var own: Store.themeOwn
    readonly property bool hasOwn: Object.keys(own).length > 0
    readonly property string current: Store.wallpaperFor(bar.output)

    function choose(file) {
        const key = everywhere ? "*" : bar.output;
        if (forTheme) {
            const mine = everywhere ? {} : Object.assign({}, own);
            mine[key] = file;
            Store.setThemeOwn(mine);
        } else {
            const next = everywhere ? {} : Object.assign({}, Store.wallpapers);
            next[key] = file;
            Store.wallpapers = next;
            if (hasOwn) { // the theme's own would hide this pick
                const mine = everywhere ? {} : Object.assign({}, own);
                delete mine[key];
                Store.setThemeOwn(mine);
            }
        }
        Store.save();
    }
    function forgetOwn() {
        Store.setThemeOwn(null);
        Store.save();
    }
    Component.onCompleted: Thumbs.refresh()
    tools: [
        IconButton { label: menu.forTheme ? "For " + Store.themeKey : "Any theme"; prominent: menu.forTheme; onClicked: menu.forTheme = !menu.forTheme },
        IconButton { label: menu.everywhere ? "All monitors" : "This monitor"; onClicked: menu.everywhere = !menu.everywhere }
    ]
    // The theme too, as in Settings → Look: each can have its own wallpaper.
    Flow {
        width: parent.width
        spacing: 6
        Repeater {
            model: Theme.themes
            IconButton { required property string modelData; height: 26; label: modelData; prominent: Theme.theme === modelData; outline: !prominent; onClicked: Config.set("theme", modelData) }
        }
    }
    Row {
        visible: Theme.modes
        spacing: 6
        Repeater {
            model: [{ label: "Light", value: "light" }, { label: "Dark", value: "dark" }]
            IconButton { required property var modelData; height: 26; label: modelData.label; prominent: Theme.mode === modelData.value; outline: !prominent; onClicked: Config.set("themeMode", modelData.value) }
        }
    }
    Label { width: parent.width; visible: Config.failure !== ""; text: Config.failure; font.pixelSize: 11; color: Theme.error; wrapMode: Text.Wrap }
    Row {
        visible: menu.hasOwn
        spacing: 8
        Label { anchors.verticalCenter: parent.verticalCenter; text: Store.themeKey + " has its own wallpaper."; font.pixelSize: 12; color: Theme.faded }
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
