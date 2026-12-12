import QtQuick
import qs.core

// A line across a card with a name set into it, over the rows it names.
Item {
    property alias text: words.text
    property alias ink: words.color
    height: 16
    Rectangle { visible: !Theme.dotted; width: parent.width; height: 1; anchors.verticalCenter: parent.verticalCenter; color: Theme.line }
    // The glass look: the line stops at the name, which sits in a pane of its own.
    Rectangle { visible: Theme.dotted; width: (parent.width - pill.width) / 2 - 4; height: 1; anchors.verticalCenter: parent.verticalCenter; color: Theme.line }
    Rectangle { visible: Theme.dotted; width: (parent.width - pill.width) / 2 - 4; height: 1; anchors { right: parent.right; verticalCenter: parent.verticalCenter } color: Theme.line }
    Rectangle {
        id: pill
        anchors.centerIn: parent; width: words.implicitWidth + 16; height: 16; radius: 8; color: Theme.dotted ? Theme.cell : Theme.surface
        border.width: Theme.dotted ? 1 : 0; border.color: Theme.cellEdge
        Label { id: words; anchors.centerIn: parent; font.pixelSize: 11 }
    }
}
