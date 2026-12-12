import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Services.Pipewire
import qs.core
import qs.widgets

Card {
    id: card
    padding: bar.compact ? 4 : slim ? 5 : 8
    fullNeeds: 90
    slimNeeds: 72
    readonly property var sink: Pipewire.defaultAudioSink
    PwObjectTracker { objects: [card.sink] }

    component Button: Tile {
        id: button
        property string kind: ""
        bar: card.bar
        slim: card.slim
        height: slim ? 30 : 36
        chosen: card.bar.menuSpot === button
        Component.onCompleted: if (kind) card.bar.register(kind, button)
        onClicked: if (kind) card.bar.open(kind, button, null)
    }
    Grid {
        anchors.horizontalCenter: parent.horizontalCenter
        columns: card.bar.compact ? 1 : 4
        columnSpacing: 8
        rowSpacing: 2
        Button {
            kind: "network"; code: Networking.wifiEnabled ? 0xEB52 : 0xECFA
            tip: Tunnels.installed ? ["Network", "VPN: " + Tunnels.summary] : ["Network"]
            // The VPN's state, always in view: a shield when protected, a warning one when not.
            Rectangle {
                anchors { right: parent.right; top: parent.top; topMargin: 2 }
                visible: Tunnels.badge
                width: 13; height: 13; radius: Theme.round(7)
                color: Tunnels.connected ? Theme.primary : Tunnels.busy ? Theme.secondary : Theme.error
                Glyph { anchors.centerIn: parent; code: Tunnels.connected ? 0xEB22 : 0xECF8; size: 10; color: Theme.surface }
            }
        }
        Button { kind: "bluetooth"; code: Bluetooth.defaultAdapter?.enabled ? 0xEA37 : 0xECEB; tip: ["Bluetooth"] }
        Button {
            kind: "audio"
            code: card.sink?.audio?.muted ? 0xF1C3 : 0xEB51
            tip: ["Sound", card.sink?.audio ? Math.round(card.sink.audio.volume * 100) + "%" : ""]
            onScrolled: steps => { if (card.sink?.audio) card.sink.audio.volume = Math.max(0, Math.min(card.sink.audio.volume + steps * 0.05, 1.5)); }
        }
        Button { kind: "control"; code: 0xEC38; tip: ["Control center"] }
        Button { kind: "launcher"; visible: !card.bar.compact || card.bar.menuKind === "launcher"; code: 0xEBB6; tip: ["Apps"] }
        Button { kind: "clipboard"; visible: !card.bar.compact || card.bar.menuKind === "clipboard"; code: 0xEA6F; tip: ["Clipboard"] }
        Button { visible: !card.bar.compact; code: 0xEAE2; tip: ["Lock"]; onClicked: Quickshell.execDetached(Config.locking()) }
        Button { kind: "session"; visible: !card.bar.compact || card.bar.menuKind === "session"; code: 0xEB0D; tip: ["Session"] }
    }
}
