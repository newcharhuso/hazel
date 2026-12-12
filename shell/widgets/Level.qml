import QtQuick
import qs.core

// A bar from 0 to 1, red once the value is past it; draggable when `adjustable`.
Item {
    id: root

    property real value: 0
    property bool adjustable: false
    property color fill: Theme.primary
    property bool scrolls: false // the wheel moves it too
    property real limit: 1       // how far the wheel can take it
    readonly property color shade: value > 1.005 ? Theme.error : fill
    signal moved(real value)
    height: adjustable ? 20 : (Theme.dotted || Theme.own ? (Theme.phantom ? 10 : 8) : 6)

    // Nothing's look: a row of dots, the lit ones up to the value. NieR's: a row of narrow blocks, as its bars.
    Row {
        visible: Theme.dotted || Theme.own
        anchors.verticalCenter: parent.verticalCenter
        spacing: Theme.nier ? 2 : 3
        readonly property int count: Math.max(8, Math.floor((root.width + spacing) / (Theme.nier ? 6 : Theme.phantom ? 8 : 9)))
        Repeater {
            model: parent.count
            Rectangle {
                required property int index
                readonly property real gap: Theme.nier ? 2 : 3
                width: (root.width - (parent.count - 1) * gap) / parent.count; height: Theme.nier ? 8 : Theme.phantom ? 10 : width; radius: Theme.own ? 0 : width / 2
                // Phantom's blocks lean, as its gauges do.
                transform: Matrix4x4 { matrix: Theme.phantom ? Qt.matrix4x4(1, -0.4, 0, 2, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) : Qt.matrix4x4() }
                color: (index + 0.5) / parent.count <= Math.min(root.value, 1) ? root.shade : Theme.soft
            }
        }
    }
    Rectangle {
        visible: !Theme.dotted && !Theme.own
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width; height: 6; radius: Theme.round(3)
        color: Theme.soft
        Rectangle { width: Math.max(Math.min(root.value, 1) * parent.width, 6); height: 6; radius: Theme.round(3); color: root.shade }
    }
    Rectangle {
        visible: root.adjustable
        x: Math.min(root.value, 1) * (root.width - width)
        anchors.verticalCenter: parent.verticalCenter
        width: Theme.nier ? 6 : Theme.phantom ? 8 : Theme.dotted ? 10 : 14; height: Theme.nier ? 16 : Theme.phantom ? 18 : width; radius: Theme.own ? 0 : width / 2
        color: Theme.phantom ? Theme.ink : Theme.dotted || Theme.nier ? Theme.primary : root.shade
        rotation: Theme.phantom ? 15 : 0
        border.width: Theme.own ? (Theme.phantom ? 2 : 1) : 0; border.color: Theme.surface
    }
    MouseArea {
        anchors.fill: parent
        enabled: root.adjustable
        preventStealing: true
        function at(x) { root.moved(Math.max(0, Math.min(1, x / width))); }
        onPressed: event => at(event.x)
        onPositionChanged: event => at(event.x)
        onWheel: event => {
            if (root.scrolls) root.moved(Math.max(0, Math.min(root.limit, root.value + (event.angleDelta.y > 0 ? 0.05 : -0.05))));
            else event.accepted = false;
        }
    }
}
