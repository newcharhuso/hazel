import QtQuick
import qs.core

// A button with an icon, a label or both. Ghost unless prominent, outline or danger.
Rectangle {
    id: root

    property int code: 0
    property string label: ""
    property bool prominent: false
    property bool outline: false
    property bool danger: false
    property color tint: Theme.ink
    readonly property color content: prominent ? Theme.primaryInk : danger ? Theme.surface : tint
    signal clicked

    width: label ? inner.implicitWidth + 20 : 28
    height: 28
    radius: Theme.dotted ? height / 2 : 9
    color: prominent ? Theme.primary : danger ? Theme.error : (mouse.containsMouse ? Theme.soft : "transparent")
    border.width: outline ? 1 : 0
    border.color: Theme.alpha(Theme.ink, 0.22)
    opacity: enabled ? 1 : 0.4

    Row {
        id: inner
        anchors.centerIn: parent
        spacing: 5
        Glyph { anchors.verticalCenter: parent.verticalCenter; visible: root.code > 0; code: Math.max(root.code, 32); size: root.label ? 13 : 15; color: root.content }
        Label { anchors.verticalCenter: parent.verticalCenter; visible: root.label !== ""; text: root.label; font.pixelSize: 12; color: root.content }
    }
    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.clicked() }
}
