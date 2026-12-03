import QtQuick
import qs.core
import qs.widgets

Card {
    id: card
    padding: bar.compact ? 4 : 6
    Grid {
        anchors.horizontalCenter: parent.horizontalCenter
        columns: card.bar.compact ? 1 : 2
        spacing: card.bar.compact ? 2 : 8
        Tile {
            bar: card.bar
            code: Store.dnd ? 0xECE9 : 0xEA35
            lit: Store.dnd
            tip: [Store.dnd ? "Do Not Disturb is on" : "Do Not Disturb"]
            onClicked: { Store.dnd = !Store.dnd; Store.save(); }
        }
        Tile {
            bar: card.bar
            code: 0xEF0E
            lit: Idle.caffeine
            tip: [Idle.caffeine ? "Staying awake: idle locking is off" : "Keep awake"]
            onClicked: Idle.caffeine = !Idle.caffeine
        }
    }
}
