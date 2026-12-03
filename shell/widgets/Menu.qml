import QtQuick
import qs.core

// The frame of a menu: a title with its buttons, then a column that scrolls once the screen is too short.
Item {
    id: root

    required property var bar
    property string title: ""
    property int titleCode: 0
    property int menuWidth: 340
    property alias tools: toolRow.data
    property alias view: flick
    default property alias content: column.data
    readonly property int head: title ? 38 : 0
    implicitHeight: head + column.implicitHeight
    focus: true
    Keys.onEscapePressed: bar.close()

    Glyph { id: mark; y: 5; visible: root.titleCode > 0; code: Math.max(root.titleCode, 32); size: 18; color: Theme.primary }
    Label { y: 4; x: mark.visible ? 26 : 0; width: parent.width - toolRow.width - 8 - x; text: root.title; font.pixelSize: 15; font.bold: root.titleCode > 0 }
    Row { id: toolRow; anchors.right: parent.right; spacing: 2; height: 28 }
    Flickable {
        id: flick
        y: root.head
        width: parent.width
        height: Math.max(0, parent.height - y)
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column { id: column; width: flick.width; spacing: 6 }
    }
}
