import QtQuick
import qs.core
import qs.widgets

Card {
    id: card
    padding: 0
    implicitHeight: 48
    Item {
        id: face
        width: card.width; height: 48
        Component.onCompleted: card.bar.register("notifications", face)
        Row {
            anchors.centerIn: parent
            spacing: 8
            Glyph { anchors.verticalCenter: parent.verticalCenter; code: Notices.unread ? 0xED07 : 0xEA35; size: 16; color: Notices.unread ? Theme.primary : Theme.ink }
            Label { anchors.verticalCenter: parent.verticalCenter; text: "Notifications"; font.pixelSize: 12 }
            Badge { anchors.verticalCenter: parent.verticalCenter; count: Notices.unread }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: card.bar.open("notifications", face, null) }
    }
}
