import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.core

// A monitor's wallpaper. Changing it fades from the old picture to the new one.
PanelWindow {
    id: root

    required property string output
    signal asked(real x, real y) // right click on the desktop
    readonly property string path: Config.path(Store.wallpapers[output] ?? Store.wallpapers["*"] ?? Config.values.wallpaper ?? "")

    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Ignore
    color: Theme.surface
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "hazel-wallpaper"

    component Picture: Image {
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        cache: false
        sourceSize: Qt.size(root.width * root.screen.devicePixelRatio, root.height * root.screen.devicePixelRatio)
    }
    Picture { id: shown }
    Picture {
        id: next
        opacity: 0
        onStatusChanged: if (status === Image.Ready && source.toString() !== "") fade.restart()
    }
    NumberAnimation { id: fade; target: next; property: "opacity"; from: 0; to: 1; duration: 500; onFinished: shown.source = next.source }
    // Once the picture underneath has caught up, the one on top can go.
    Connections {
        target: shown
        function onStatusChanged() { if (shown.status === Image.Ready && shown.source === next.source) { next.opacity = 0; next.source = ""; } }
    }
    function change() { if (path && width > 0) next.source = "file://" + encodeURI(path).replace(/#/g, "%23").replace(/\?/g, "%3F"); }
    onPathChanged: change()
    onWidthChanged: if (shown.source.toString() === "") change()

    MouseArea { anchors.fill: parent; acceptedButtons: Qt.RightButton; onClicked: mouse => root.asked(mouse.x, mouse.y) }
}
