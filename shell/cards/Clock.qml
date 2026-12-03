import QtQuick
import Quickshell
import qs.core
import qs.widgets

Card {
    id: card
    padding: 0
    implicitHeight: 64
    SystemClock { id: now; precision: SystemClock.Minutes }
    Item {
        id: face
        width: card.width; height: 64
        Component.onCompleted: card.bar.register("calendar", face)
        Label { x: 14; anchors.verticalCenter: parent.verticalCenter; text: Config.time(now.date); font.pixelSize: 32; font.weight: Font.Medium }
        Rectangle {
            anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
            width: 46; height: 46; radius: 9; color: "transparent"; border.color: Theme.line
            Column {
                anchors.centerIn: parent
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: Config.date(now.date, "ddd"); font.pixelSize: 12 }
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: Config.date(now.date, "dd"); font.pixelSize: 13 }
            }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: card.bar.open("calendar", face, null) }
    }
}
