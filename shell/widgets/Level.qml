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
    height: adjustable ? 20 : 6

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width; height: 6; radius: 3
        color: Theme.soft
        Rectangle { width: Math.max(Math.min(root.value, 1) * parent.width, 6); height: 6; radius: 3; color: root.shade }
    }
    Rectangle {
        visible: root.adjustable
        x: Math.min(root.value, 1) * (root.width - width)
        anchors.verticalCenter: parent.verticalCenter
        width: 14; height: 14; radius: 7
        color: root.shade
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
