import QtQuick
import Quickshell.Services.Mpris
import qs.core
import qs.widgets

Card {
    id: card
    readonly property var player: Mpris.players.values.find(p => p.isPlaying && p.trackTitle)
        ?? Mpris.players.values.find(p => p.trackTitle) ?? null
    readonly property bool media: player !== null
    padding: 0
    implicitHeight: slim ? 46 : 68
    fullNeeds: 68
    slimNeeds: 46
    Item {
        id: face
        width: card.width; height: card.implicitHeight
        Component.onCompleted: card.bar.register("media", face)
        Art { x: card.slim ? 7 : 11; anchors.verticalCenter: parent.verticalCenter; size: card.slim ? 32 : 46; player: card.player }
        Column {
            x: card.slim ? 47 : 66; width: parent.width - (card.slim ? 57 : 76); anchors.verticalCenter: parent.verticalCenter
            spacing: 2
            Label { width: parent.width; text: card.player?.trackTitle ?? ""; font.pixelSize: 12 }
            Label { width: parent.width; text: card.player?.trackArtist ?? ""; font.pixelSize: 12; color: Theme.faded }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: card.bar.open("media", face, null)
            onWheel: event => { if (event.angleDelta.y > 0) card.player?.previous(); else if (event.angleDelta.y < 0) card.player?.next(); }
        }
    }
}
