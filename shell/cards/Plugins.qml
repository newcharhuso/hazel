import QtQuick
import Quickshell.Services.UPower
import qs.core
import qs.widgets

Card {
    id: card
    readonly property var battery: UPower.displayDevice
    padding: bar.compact ? 4 : slim ? 5 : 8
    fullNeeds: 40 + 16
    slimNeeds: 36 + 10
    Grid {
        anchors.horizontalCenter: parent.horizontalCenter
        columns: card.bar.compact ? 1 : 4
        spacing: card.bar.compact ? 2 : card.slim ? 6 : 8
        Tile {
            id: downloads
            bar: card.bar
            slim: card.slim
            readonly property bool idle: Downloads.pending.length + Downloads.active.length + Downloads.failed.length + Downloads.unseen.length === 0
            visible: Downloads.anything && !(Downloads.ui.hide_when_idle === true && idle && !chosen)
            code: 0xEA96
            caption: Downloads.ui.show_speed !== false && Downloads.speed > 0
                ? Downloads.bytes(Downloads.speed).replace(/ (.)B$/, "$1") : ""
            height: card.slim ? 36 : card.bar.compact ? 36 : 40
            chosen: card.bar.menuSpot === downloads
            tip: ["Downloads"].concat(Downloads.pending.length ? [Downloads.pending.length + " waiting for approval"] : [],
                Downloads.unseen.map(u => "Finished: " + u.name).slice(0, 3))
            Component.onCompleted: card.bar.register("downloads", downloads)
            onClicked: card.bar.open("downloads", downloads, null)
            Badge { anchors { right: parent.right; top: parent.top } count: Downloads.pending.length; height: 13 }
            Rectangle {
                anchors { right: parent.right; top: parent.top }
                visible: Downloads.pending.length === 0 && Downloads.unseen.length > 0
                width: 13; height: 13; radius: Theme.round(7); color: Theme.primary
                Glyph { anchors.centerIn: parent; code: 0xEA5E; size: 10; color: Theme.primaryInk }
            }
        }
        Tile {
            id: phone
            bar: card.bar
            slim: card.slim
            visible: System.phone
            code: 0xEA8A
            caption: System.phoneCharge >= 0 ? System.phoneCharge + "%" : ""
            height: card.slim ? 36 : card.bar.compact ? 36 : 40
            chosen: card.bar.menuSpot === phone
            tip: ["Phone"].concat(System.phoneCharge >= 0 ? ["Battery " + System.phoneCharge + "%" + (System.phoneCharging ? ", charging" : "")] : [])
            Component.onCompleted: card.bar.register("phone", phone)
            onClicked: card.bar.open("phone", phone, null)
        }
        Tile {
            id: display
            bar: card.bar
            slim: card.slim
            code: 0xEB30
            height: card.slim ? 36 : card.bar.compact ? 36 : 40
            chosen: card.bar.menuSpot === display
            tip: ["Displays", "Brightness " + Math.round(Displays.level(card.bar.output) * 100) + "%", "Scroll to change"]
            Component.onCompleted: card.bar.register("display", display)
            onClicked: card.bar.open("display", display, null)
            onScrolled: steps => Displays.setLevel(card.bar.output, Displays.level(card.bar.output) + steps * 0.05)
        }
        Tile {
            id: power
            bar: card.bar
            slim: card.slim
            readonly property bool present: card.battery?.isLaptopBattery ?? false
            readonly property bool charging: !UPower.onBattery
            code: !present ? 0xEA38 : charging ? 0xEA33 : 0xEA31
            caption: present ? Math.round(card.battery.percentage * 100) + "%" : ""
            height: card.slim ? 36 : 40
            chosen: card.bar.menuSpot === power
            tip: ["Battery and power"]
            Component.onCompleted: card.bar.register("battery", power)
            onClicked: card.bar.open("battery", power, null)
        }
    }
}
