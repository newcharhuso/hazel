import QtQuick
import qs.core
import qs.widgets

Card {
    id: card
    padding: 0
    implicitHeight: slim ? 34 : 48
    fullNeeds: 48
    slimNeeds: 34
    Item {
        id: face
        width: card.width; height: card.implicitHeight
        Component.onCompleted: card.bar.register("notifications", face)
        Row {
            id: row
            anchors.centerIn: parent
            spacing: 8
            Glyph { anchors.verticalCenter: parent.verticalCenter; code: Notices.unread ? 0xED07 : 0xEA35; size: 16; color: Notices.unread ? Theme.primary : Theme.ink }
            Label { anchors.verticalCenter: parent.verticalCenter; text: "Notifications"; font.capitalization: Theme.own ? Font.AllUppercase : Font.MixedCase; font.letterSpacing: Theme.own ? 1.5 : 0; font.family: Theme.display; font.pixelSize: card.slim ? 12 : Theme.dotted ? 16 : 12; font.weight: Theme.dotted ? Font.Bold : Font.DemiBold }
        }
        // Beside the row, not in it, so a new count never moves the bell and the word.
        Badge { anchors { left: row.right; leftMargin: 8; verticalCenter: parent.verticalCenter } count: Notices.unread }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: card.bar.open("notifications", face, null) }
    }
}
