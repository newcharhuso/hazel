import QtQuick
import Quickshell
import qs.core
import qs.widgets

// Mullvad's part of the network menu: one card, with its settings folded away until the top of it is clicked.
Rectangle {
    id: root
    property bool open: false
    property bool choosing: false
    readonly property var found: {
        const typed = search.text.trim().toLowerCase();
        return Vpn.places.filter(p => typed ? p.name.toLowerCase().includes(typed) : p.city === "").slice(0, 6);
    }
    Component.onCompleted: { Vpn.error = ""; Vpn.refresh(); }
    onOpenChanged: if (!open) choosing = false

    height: inside.height
    radius: Theme.round(10)
    color: Theme.alpha(Theme.ink, Vpn.connected ? 0.16 : 0.06)
    border.width: 1
    border.color: Theme.alpha(Theme.ink, Vpn.connected ? 0.3 : 0.08)

    function pick(place) {
        Vpn.run(["relay", "set", "location", place.country].concat(place.city ? [place.city] : []));
        choosing = false;
        search.text = "";
    }

    Column {
        id: inside
        width: parent.width
        Entry {
            color: "transparent"
            border.width: 0
            code: Vpn.connected ? 0xEB22 : Vpn.state === "disconnected" ? 0xECF8 : 0xEB24
            title: "Mullvad VPN"
            detail: Vpn.summary
            onClicked: root.open = !root.open
            IconButton { code: root.open ? 0xEA62 : 0xEA5F; onClicked: root.open = !root.open }
            IconButton { label: Vpn.connected || Vpn.state === "connecting" ? "Disconnect" : "Connect"; outline: true; onClicked: Vpn.toggle() }
        }
        Column {
            x: 8
            width: parent.width - 16
            spacing: 4
            visible: root.open
            bottomPadding: 8
            Rectangle { width: parent.width; height: 1; color: Theme.line }
            Entry {
                height: 30
                code: 0xEB54
                title: "Change location"
                selected: root.choosing
                onClicked: { root.choosing = !root.choosing; if (root.choosing) { Vpn.loadPlaces(); search.forceActiveFocus(); } }
            }
            Column {
                width: parent.width
                spacing: 4
                visible: root.choosing
                Rectangle {
                    width: parent.width; height: 32; radius: Theme.round(9); color: Theme.soft
                    TextInput {
                        id: search
                        x: 10; width: parent.width - 20
                        anchors.verticalCenter: parent.verticalCenter
                        color: Theme.ink; font.family: Theme.font; font.pixelSize: 12
                        clip: true
                        onAccepted: if (root.found.length) root.pick(root.found[0])
                        Keys.onEscapePressed: root.choosing = false
                        Label { visible: search.text === ""; text: "Country or city, then Enter"; font.pixelSize: 12; color: Theme.faded }
                    }
                }
                Repeater {
                    model: ScriptModel { values: root.found }
                    Entry {
                        required property var modelData
                        height: 28
                        title: modelData.name
                        onClicked: root.pick(modelData)
                    }
                }
            }
            Entry {
                height: 30
                visible: Vpn.connected
                code: 0xEB13
                title: "Reconnect"
                onClicked: Vpn.run(["reconnect"])
            }
            Entry {
                height: 30
                code: Vpn.autoConnect ? 0xEB28 : 0xEB2C
                title: "Connect at startup"
                onClicked: Vpn.run(["auto-connect", "set", Vpn.autoConnect ? "off" : "on"])
            }
            Entry {
                height: 30
                code: Vpn.lockdown ? 0xEB28 : 0xEB2C
                title: "Block internet without VPN"
                onClicked: Vpn.run(["lockdown-mode", "set", Vpn.lockdown ? "off" : "on"])
            }
        }
        // Shown folded or not: a refusal must not hide.
        Label {
            x: 10; width: parent.width - 20
            visible: Vpn.error !== ""
            text: Vpn.error
            bottomPadding: 8
            wrapMode: Text.Wrap; font.pixelSize: 11; color: Theme.error
        }
    }
}
