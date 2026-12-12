import QtQuick
import Quickshell
import qs.core
import qs.widgets

Card {
    id: card
    padding: 0
    implicitHeight: slim ? 46 : 64
    fullNeeds: 64
    slimNeeds: 46
    SystemClock { id: now; precision: SystemClock.Minutes }
    Item {
        id: face
        width: card.width; height: card.implicitHeight
        Component.onCompleted: card.bar.register("calendar", face)
        Ransom { visible: Theme.phantom; x: 12; anchors.verticalCenter: parent.verticalCenter; text: Config.time(now.date); size: card.slim ? 18 : 26 }
        Label { visible: !Theme.phantom; x: 14; anchors.verticalCenter: parent.verticalCenter; text: Config.time(now.date); font.family: Theme.display; font.pixelSize: card.slim ? 24 : Theme.dotted ? 38 : 32; font.weight: Theme.dotted ? Font.Bold : Font.Medium }
        Rectangle {
            anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
            width: card.slim ? 34 : 46; height: width; radius: Theme.round(9); color: "transparent"; border.color: Theme.line
            Column {
                anchors.centerIn: parent
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: Config.date(now.date, "ddd"); font.pixelSize: card.slim ? 9 : 12 }
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: Config.date(now.date, "dd"); font.pixelSize: card.slim ? 10 : 13 }
            }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: card.bar.open("calendar", face, null) }
    }
}
