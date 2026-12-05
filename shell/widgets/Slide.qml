import QtQuick
import qs.core

// A button, a slider and what it stands at.
Item {
    id: root

    property int code: 0
    property bool lit: false
    property real value: 0
    property string text: Math.round(value * 100) + "%"
    property color fill: Theme.primary
    property real limit: 1
    signal moved(real value)
    signal tapped
    width: parent ? parent.width : 0
    height: 28

    IconButton { id: button; code: root.code; prominent: root.lit; onClicked: root.tapped() }
    Level { x: 36; width: root.width - 36 - 52; anchors.verticalCenter: parent.verticalCenter; adjustable: true; scrolls: true; limit: root.limit; fill: root.fill; value: root.value; onMoved: v => root.moved(v) }
    Label { anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: root.text; font.pixelSize: 11 }
}
