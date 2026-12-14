import QtQuick
import qs.core

// Holds whichever menu is open. It keeps the last one while the panel closes.
Item {
    id: root

    required property var bar
    property string kind: ""
    readonly property Item page: loader.item
    readonly property int menuWidth: page?.menuWidth ?? 340
    readonly property real wanted: (page?.implicitHeight ?? 0) + 28

    readonly property var pages: ({
        downloads: "Downloads.qml", approve: "Approve.qml", auth: "Auth.qml", calendar: "Calendar.qml", session: "Session.qml", audio: "Audio.qml",
        battery: "Battery.qml", media: "Media.qml", launcher: "Launcher.qml", notifications: "Notifications.qml",
        tray: "TrayMenu.qml", dock: "DockMenu.qml", dockadd: "Launcher.qml", network: "Network.qml", bluetooth: "Bluetooth.qml", earbuds: "Earbuds.qml", clipboard: "Clipboard.qml",
        wallpaper: "Wallpapers.qml", settings: "Settings.qml", phone: "Phone.qml", messages: "Messages.qml", control: "Control.qml", display: "Display.qml", weather: "Forecast.qml"
    })

    Loader {
        id: loader
        anchors.fill: parent
        focus: true
        function refresh() {
            const file = root.pages[root.kind];
            Theme.openedAt = Date.now(); // before its rows are made, which ask it
            if (file) setSource(Qt.resolvedUrl(file), { bar: root.bar });
            else source = "";
        }
    }
    onKindChanged: loader.refresh()
    Connections { target: root.bar; function onMenuArgChanged() { if (["tray", "dock", "calendar"].includes(root.bar.menuKind)) loader.refresh(); } }
}
