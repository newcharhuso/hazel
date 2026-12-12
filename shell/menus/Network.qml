import QtQuick
import Quickshell.Networking
import qs.core
import qs.widgets

Menu {
    id: menu
    title: "Network"
    menuWidth: 400
    property var asking: null // the secured network whose password is being typed
    property string failed: ""
    readonly property var devices: Networking.devices.values
    readonly property var wifi: devices.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var networks: wifi ? [...wifi.networks.values].filter(n => n.name)
        .sort((a, b) => (b.connected - a.connected) || (b.known - a.known) || (b.signalStrength - a.signalStrength)).slice(0, 30) : []

    // Look for networks only while the list is open.
    Binding { target: menu.wifi; property: "scannerEnabled"; value: true; when: menu.wifi !== null }
    Component.onDestruction: if (wifi) wifi.scannerEnabled = false

    tools: [ IconButton {
        code: Networking.wifiEnabled ? 0xEB52 : 0xECFA
        prominent: Networking.wifiEnabled
        onClicked: Networking.wifiEnabled = !Networking.wifiEnabled
    } ]

    function pick(n) {
        failed = "";
        if (n.connected) n.disconnect();
        else if (n.known || n.security === WifiSecurityType.Open) n.connect();
        else asking = asking === n ? null : n;
    }

    Mullvad { width: parent.width; visible: Vpn.installed }
    OtherVpns { width: parent.width; visible: Tunnels.others.length > 0 || Tunnels.canAdd }
    Rectangle { width: parent.width; height: 1; color: Theme.line; visible: Tunnels.installed || Tunnels.canAdd }
    Repeater {
        model: menu.devices.filter(d => d.type !== DeviceType.Wifi && d.connected)
        Entry {
            required property var modelData
            code: 0xF09F
            title: "Wired"
            detail: modelData.name
            selected: true
        }
    }
    Label {
        visible: menu.networks.length === 0
        text: !menu.wifi ? "No Wi-Fi adapter" : Networking.wifiEnabled ? "Looking for networks…" : "Wi-Fi is off"
        font.pixelSize: 12; color: Theme.faded
    }
    Repeater {
        model: menu.networks
        Column {
            id: row
            required property var modelData
            width: parent.width
            spacing: 4
            Connections { target: row.modelData; function onConnectionFailed() { menu.failed = row.modelData.name; menu.asking = row.modelData; } }
            Entry {
                readonly property int bars: Math.min(3, Math.floor(row.modelData.signalStrength * 4))
                code: [0xEBA3, 0xEBA4, 0xEBA5, 0xEB52][bars]
                title: row.modelData.name
                detail: row.modelData.stateChanging ? "Connecting…" : menu.failed === row.modelData.name ? "Could not connect"
                    : row.modelData.connected ? "Connected · click to disconnect" : row.modelData.known ? "Saved" : ""
                selected: row.modelData.connected
                onClicked: menu.pick(row.modelData)
                Glyph { visible: row.modelData.security !== WifiSecurityType.Open; code: 0xEAE2; size: 12; color: parent.parent.quiet; anchors.verticalCenter: parent.verticalCenter }
                IconButton { visible: row.modelData.known && !row.modelData.connected; code: 0xEB41; onClicked: row.modelData.forget() }
            }
            Rectangle {
                visible: menu.asking === row.modelData
                width: parent.width; height: 34; radius: Theme.round(10); color: Theme.soft
                TextInput {
                    id: password
                    x: 11; width: parent.width - 22
                    anchors.verticalCenter: parent.verticalCenter
                    echoMode: TextInput.Password
                    color: Theme.ink; font.family: Theme.font; font.pixelSize: 13
                    clip: true
                    onVisibleChanged: if (visible) forceActiveFocus(); else text = ""
                    onAccepted: { if (text.length >= 8) { menu.failed = ""; row.modelData.connectWithPsk(text); menu.asking = null; } }
                    Keys.onEscapePressed: menu.asking = null
                    Label { visible: password.text === ""; text: "Password, then Enter"; color: Theme.faded; font.pixelSize: 12 }
                }
            }
        }
    }
}
