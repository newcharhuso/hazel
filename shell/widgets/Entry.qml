import QtQuick
import qs.core

// A row in a menu.
Rectangle {
    id: root

    property int code: 0
    property string icon: ""
    property string title: ""
    property string detail: ""
    property bool selected: false
    property bool clickable: true // false: only its buttons do anything
    property color mark: "transparent" // a coloured edge, to tell kinds of rows apart
    default property alias actions: trailing.data
    signal clicked

    width: parent ? parent.width : 0
    height: detail ? 48 : 38
    radius: 10
    color: Theme.alpha(Theme.ink, selected ? 0.16 : (mouse.containsMouse ? 0.11 : 0.06))
    border.width: 1
    border.color: Theme.alpha(Theme.ink, selected ? 0.3 : 0.08)

    Rectangle { visible: root.mark.a > 0; x: 4; anchors.verticalCenter: parent.verticalCenter; width: 3; height: parent.height - 16; radius: 1.5; color: root.mark }
    MouseArea { id: mouse; anchors.fill: parent; enabled: root.clickable; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.clicked() }
    Glyph { id: glyph; x: 10; anchors.verticalCenter: parent.verticalCenter; visible: root.code > 0; code: Math.max(root.code, 32); size: 16 }
    Image { x: 9; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20; sourceSize: Qt.size(40, 40); source: root.icon; visible: root.icon !== "" }
    Column {
        x: root.code > 0 || root.icon !== "" ? 38 : 11
        width: parent.width - x - trailing.width - 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1
        Label { width: parent.width; text: root.title; font.pixelSize: 12 }
        Label { width: parent.width; visible: root.detail !== ""; text: root.detail; font.pixelSize: 10; color: Theme.faded }
    }
    Row { id: trailing; anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } spacing: 2 }
}
