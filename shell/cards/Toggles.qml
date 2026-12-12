import QtQuick
import Quickshell.Services.Pipewire
import qs.core
import qs.widgets

Card {
    id: card
    padding: bar.compact ? 4 : slim ? 4 : 6
    fullNeeds: (Theme.dotted ? 40 : 34) + 12
    slimNeeds: 30 + 8
    readonly property var source: Pipewire.defaultAudioSource
    PwObjectTracker { objects: [card.source] }
    Grid {
        anchors.horizontalCenter: parent.horizontalCenter
        columns: card.bar.compact ? 1 : 4
        spacing: card.bar.compact ? 2 : card.slim ? 6 : 8
        Tile {
            bar: card.bar
            slim: card.slim
            code: Store.dnd ? 0xECE9 : 0xEA35
            lit: Store.dnd
            tip: [Store.dnd ? "DND is on" : "DND"]
            onClicked: { Store.dnd = !Store.dnd; Store.save(); }
        }
        Tile {
            bar: card.bar
            slim: card.slim
            code: 0xEF0E
            lit: Idle.caffeine
            tip: [Idle.caffeine ? "Staying awake: idle locking is off" : "Keep awake"]
            onClicked: Idle.caffeine = !Idle.caffeine
        }
        // This monitor's night light: click switches it, the wheel warms it, right click shows every monitor.
        Tile {
            id: night
            bar: card.bar
            slim: card.slim
            readonly property var now: Displays.night(card.bar.output)
            code: 0xEAF8
            lit: now.on
            chosen: card.bar.menuSpot === night
            tip: [now.on ? "Night light · " + now.temp + " K" : "Night light", "Scroll: warmer or cooler", "Right click: all screens"]
            onClicked: Displays.setNight(card.bar.output, { on: !now.on })
            onRightClicked: card.bar.open("display", night, null)
            onScrolled: steps => Displays.setNight(card.bar.output, { on: true, temp: Math.max(2000, Math.min(6500, now.temp - steps * 200)) })
        }
        Tile {
            bar: card.bar
            slim: card.slim
            visible: !card.bar.compact && card.source !== null
            readonly property bool muted: card.source?.audio?.muted ?? false
            code: muted ? 0xED16 : 0xEAF0
            lit: muted
            tip: [muted ? "Microphone muted" : "Mute microphone"]
            onClicked: if (card.source?.audio) card.source.audio.muted = !muted
        }
    }
}
