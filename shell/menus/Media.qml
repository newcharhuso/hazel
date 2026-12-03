import QtQuick
import Quickshell.Services.Mpris
import qs.core
import qs.widgets

Menu {
    id: menu
    title: "Playing"
    readonly property var players: Mpris.players.values.filter(p => p.trackTitle)
    property var chosen: null
    readonly property var player: players.includes(chosen) ? chosen : (players.find(p => p.isPlaying) ?? players[0] ?? null)

    function clock(s) { s = Math.max(0, Math.floor(s)); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0"); }
    Timer { interval: 1000; repeat: true; running: menu.player?.isPlaying ?? false; onTriggered: menu.player.positionChanged() }

    Label { visible: menu.player === null; text: "Nothing is playing"; font.pixelSize: 12; color: Theme.faded }
    Row {
        visible: menu.player !== null
        width: parent.width
        spacing: 12
        Art { size: 76; player: menu.player }
        Column {
            width: parent.width - 88
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Label { width: parent.width; text: menu.player?.trackTitle ?? ""; wrapMode: Text.Wrap; maximumLineCount: 2 }
            Label { width: parent.width; text: menu.player?.trackArtist ?? ""; font.pixelSize: 12; color: Theme.faded }
            Label { width: parent.width; text: menu.player?.identity ?? ""; font.pixelSize: 10; color: Theme.faded }
        }
    }
    Column {
        width: parent.width
        visible: (menu.player?.lengthSupported ?? false) && menu.player.length > 0
        Level {
            width: parent.width
            adjustable: menu.player?.canSeek ?? false
            value: menu.player && menu.player.length > 0 ? menu.player.position / menu.player.length : 0
            onMoved: v => menu.player.position = v * menu.player.length
        }
        Item {
            width: parent.width; height: 16
            Label { text: menu.clock(menu.player?.position ?? 0); font.pixelSize: 10; color: Theme.faded }
            Label { anchors.right: parent.right; text: menu.clock(menu.player?.length ?? 0); font.pixelSize: 10; color: Theme.faded }
        }
    }
    Row {
        visible: menu.player !== null
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 14
        IconButton { code: 0xED48; enabled: menu.player?.canGoPrevious ?? false; onClicked: menu.player.previous() }
        IconButton { code: menu.player?.isPlaying ? 0xED45 : 0xED46; prominent: true; onClicked: menu.player.togglePlaying() }
        IconButton { code: 0xED49; enabled: menu.player?.canGoNext ?? false; onClicked: menu.player.next() }
    }
    Repeater {
        model: menu.players.length > 1 ? menu.players : []
        Entry {
            required property var modelData
            code: 0xEAFC
            title: modelData.identity
            detail: modelData.trackTitle
            selected: menu.player === modelData
            onClicked: menu.chosen = modelData
        }
    }
}
