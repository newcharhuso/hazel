import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.core
import qs.widgets

// The menu of a right click on the desktop.
PanelWindow {
    id: root

    property point at // where the click was, on the whole screen
    property bool adding: false
    signal wallpaper
    signal done

    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "hazel-desktop-menu"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

    // The click in this window, which leaves out the sidebar as the widgets' windows do.
    readonly property point spot: Qt.point(at.x - (Config.values.side === "right" ? 0 : screen.width - width), at.y - (screen.height - height))

    MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons; onPressed: root.done() }
    Item { focus: true; Keys.onEscapePressed: root.done() }
    Rectangle {
        x: Math.max(4, Math.min(root.spot.x, root.width - width - 4))
        y: Math.max(4, Math.min(root.spot.y, root.height - height - 4))
        width: 200; height: rows.implicitHeight + 12
        radius: Theme.round(12)
        color: Theme.phantom ? "transparent" : Theme.panel
        border.width: Theme.phantom ? 0 : 1
        border.color: Theme.line
        visible: root.width > 0
        NierPaper { rules: false }
        Slab { lean: 4; drop: 5; dots: false; fill: Theme.panel }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
        Column {
            id: rows
            x: 6; y: 6; width: parent.width - 12
            spacing: 4
            Entry { code: 0xEB0B; title: "Add widget"; selected: root.adding; onClicked: root.adding = !root.adding }
            Repeater {
                model: root.adding ? Desk.kinds : []
                Entry {
                    required property var modelData
                    x: 12; width: rows.width - 12
                    code: modelData.code
                    title: modelData.label
                    onClicked: { Desk.add(modelData.kind, root.screen.name, root.spot.x, root.spot.y); root.done(); }
                }
            }
            Entry { code: 0xEB0A; title: "Change wallpaper"; onClicked: { root.wallpaper(); root.done(); } }
        }
    }
}
