import QtQuick
import qs.core

Rectangle {
    property int count: 0
    visible: count > 0
    width: Math.max(height, number.implicitWidth + 8)
    height: 15
    radius: Theme.round(height / 2)
    color: Theme.primary
    Label { id: number; anchors.centerIn: parent; text: parent.count > 99 ? "99+" : parent.count; font.pixelSize: 9; color: Theme.primaryInk }
}
