import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import qs.core
import qs.widgets

Card {
    id: card
    readonly property var player: Mpris.players.values.find(p => p.isPlaying && p.trackTitle)
        ?? Mpris.players.values.find(p => p.trackTitle) ?? null
    SystemClock { id: now; precision: SystemClock.Minutes }
    // What fits in "room": the clock, then the bell, then the cover of what is playing.
    property real room: 100000
    readonly property int least: 46 + 2 * padding
    readonly property int belled: least + 8 + 34
    readonly property int full: belled + (player !== null ? 8 + 36 : 0)
    Column {
        width: parent.width
        spacing: 8
        Item {
            id: face
            anchors.horizontalCenter: parent.horizontalCenter
            width: 40; height: 46
            Component.onCompleted: card.bar.register("calendar", face)
            Column {
                anchors.centerIn: parent
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatTime(now.date, Config.hour24 ? "HH" : "hh AP").slice(0, 2); font.pixelSize: 17 }
                Label { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatTime(now.date, "mm"); font.pixelSize: 17 }
            }
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: card.bar.open("calendar", face, null) }
        }
        Tile {
            id: bell
            visible: card.room >= card.belled
            bar: card.bar
            anchors.horizontalCenter: parent.horizontalCenter
            code: Notices.unread ? 0xED07 : 0xEA35
            chosen: card.bar.menuSpot === bell
            tip: [Notices.unread ? Notices.unread + " unread notifications" : "Notifications"]
            Component.onCompleted: card.bar.register("notifications", bell)
            onClicked: card.bar.open("notifications", bell, null)
            Badge { anchors { right: parent.right; top: parent.top; margins: 2 } count: Notices.unread; height: 13 }
        }
        Item {
            id: art
            visible: card.player !== null && card.room >= card.full
            anchors.horizontalCenter: parent.horizontalCenter
            width: 36; height: 36
            Component.onCompleted: card.bar.register("media", art)
            Art { size: 36; player: card.player }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: card.bar.open("media", art, null)
            }
        }
    }
}
