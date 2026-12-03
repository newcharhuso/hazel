import QtQuick
import Quickshell
import qs.core
import qs.widgets

// The VPN part of the network menu.
Column {
    id: root
    spacing: 6
    property bool choosing: false
    readonly property var found: {
        const typed = search.text.trim().toLowerCase();
        return Vpn.places.filter(p => typed ? p.name.toLowerCase().includes(typed) : p.city === "").slice(0, 6);
    }
    Component.onCompleted: { Vpn.error = ""; Vpn.refresh(); }

    Entry {
        code: Vpn.connected ? 0xEB22 : Vpn.state === "disconnected" ? 0xECF8 : 0xEB24
        title: "Mullvad VPN"
        detail: Vpn.summary
        selected: Vpn.connected
        onClicked: Vpn.toggle()
        IconButton { code: 0xEB13; visible: Vpn.connected; onClicked: Vpn.run(["reconnect"]) }
        IconButton { code: 0xEB54; prominent: root.choosing; onClicked: { root.choosing = !root.choosing; if (root.choosing) { Vpn.loadPlaces(); search.forceActiveFocus(); } } }
        IconButton { label: Vpn.connected || Vpn.state === "connecting" ? "Disconnect" : "Connect"; outline: true; onClicked: Vpn.toggle() }
    }
    Column {
        width: parent.width
        spacing: 4
        visible: root.choosing
        Rectangle {
            width: parent.width; height: 32; radius: 9; color: Theme.soft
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
                code: 0xEB54
                title: modelData.name
                onClicked: root.pick(modelData)
            }
        }
    }
    function pick(place) {
        Vpn.run(["relay", "set", "location", place.country].concat(place.city ? [place.city] : []));
        choosing = false;
        search.text = "";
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
    Label { width: parent.width; visible: Vpn.error !== ""; text: Vpn.error; wrapMode: Text.Wrap; font.pixelSize: 11; color: Theme.error }
    Rectangle { width: parent.width; height: 1; color: Theme.line }
}
