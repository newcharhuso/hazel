import QtQuick
import qs.core

// A line across a card with a name set into it, over the rows it names.
Item {
    property alias text: words.text
    property alias ink: words.color
    height: 16
    Rectangle { width: parent.width; height: 1; anchors.verticalCenter: parent.verticalCenter; color: Theme.line }
    Rectangle {
        anchors.centerIn: parent; width: words.implicitWidth + 16; height: 16; radius: 8; color: Theme.surface
        Label { id: words; anchors.centerIn: parent; font.pixelSize: 11 }
    }
}
