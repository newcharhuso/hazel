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
        anchors.centerIn: parent; width: words.implicitWidth + (Theme.nier ? 30 : 16); height: 16; radius: Theme.round(8); color: Theme.phantom ? Theme.primary : Theme.dotted ? Theme.cell : Theme.surface
        rotation: Theme.phantom ? -4 : 0
        border.width: Theme.dotted || Theme.nier ? 1 : 0; border.color: Theme.nier ? Theme.line : Theme.cellEdge
        Rectangle { visible: Theme.nier; x: 5; anchors.verticalCenter: parent.verticalCenter; width: 6; height: 6; color: words.color }
        Label { id: words; color: Theme.phantom ? Theme.primaryInk : Theme.ink; anchors.centerIn: parent; anchors.horizontalCenterOffset: Theme.nier ? 6 : 0; font.pixelSize: 11 }
    }
}
