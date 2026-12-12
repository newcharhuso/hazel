import QtQuick
import qs.core
import qs.widgets

// The month at a glance in the full bar. The heading opens the calendar; a day opens it there.
Card {
    id: card
    fullNeeds: 208
    slimNeeds: 158
    onVisibleChanged: if (visible) sheet.load()
    // Files can change without the shell hearing of it, as after an import.
    Timer { interval: 60000; repeat: true; running: card.visible; onTriggered: sheet.load() }
    Connections { target: card.bar; function onMenuKindChanged() { if (card.bar.menuKind === "" && card.visible) sheet.load(); } }
    Column {
        x: 8
        width: parent.width - 16
        spacing: 6
        Item {
            id: heading
            width: parent.width; height: card.slim ? 16 : 18
            Label { anchors.centerIn: parent; text: Config.date(sheet.month, "MMMM yyyy"); font.capitalization: Theme.own ? Font.AllUppercase : Font.MixedCase; font.letterSpacing: Theme.own ? 1.5 : 0; font.family: Theme.display; font.pixelSize: Theme.dotted ? 17 : 12; font.weight: Theme.dotted ? Font.Bold : Font.DemiBold }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: card.bar.open("calendar", heading, null) }
        }
        Month {
            id: sheet
            bar: card.bar
            mini: true
            cellHeight: card.slim ? 17 : 25
            onOpened: day => card.bar.open("calendar", heading, day)
        }
    }
}
