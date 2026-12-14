import QtQuick
import Quickshell.Bluetooth
import qs.core
import qs.widgets

Menu {
    id: menu
    title: "Bluetooth"
    menuWidth: 340
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var devices: adapter ? [...adapter.devices.values]
        .filter(d => d.paired || d.connected || (adapter.discovering && d.deviceName))
        .sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired) || a.name.localeCompare(b.name)) : []
    property bool searched: false
    signal go(string kind) // inside the control center, which shows the page in its own place
    // The settings of Nothing's and CMF's earphones, from their row once they are connected.
    function settings(device) {
        bar.earbuds = device.address;
        if (back) go("earbuds"); else bar.open("earbuds", bar.menuCard, null);
    }
    Component.onDestruction: if (searched && adapter) adapter.discovering = false

    tools: [
        IconButton {
            code: 0xEB1C
            visible: menu.adapter?.enabled ?? false
            prominent: menu.adapter?.discovering ?? false
            onClicked: { menu.searched = true; menu.adapter.discovering = !menu.adapter.discovering; }
        },
        IconButton {
            code: menu.adapter?.enabled ? 0xEA37 : 0xECEB
            prominent: menu.adapter?.enabled ?? false
            onClicked: if (menu.adapter) menu.adapter.enabled = !menu.adapter.enabled
        }
    ]

    Label {
        visible: menu.devices.length === 0
        text: !menu.adapter ? "No Bluetooth adapter" : !menu.adapter.enabled ? "Bluetooth is off" : "No paired devices"
        font.pixelSize: 12; color: Theme.faded
    }
    Repeater {
        model: menu.devices
        Entry {
            id: row
            required property var modelData
            code: 0xEA37
            title: modelData.name
            detail: modelData.pairing ? "Pairing…" : modelData.state === BluetoothDeviceState.Connecting ? "Connecting…"
                : modelData.connected ? "Connected" + (modelData.batteryAvailable ? " · " + Math.round(modelData.battery * 100) + "%" : "")
                : modelData.paired ? "Paired" : "Click to pair"
            selected: modelData.connected
            readonly property bool tunable: modelData.connected && Store.nothingDevice(modelData.name)
            onRightClicked: if (tunable) menu.settings(modelData)
            onTunableChanged: if (tunable) Store.peekEarbuds(modelData)
            Component.onCompleted: if (tunable) Store.peekEarbuds(modelData)
            onClicked: {
                if (modelData.connected) modelData.disconnect();
                else if (modelData.paired) modelData.connect();
                else { modelData.trusted = true; modelData.pair(); }
            }
            IconButton { visible: row.tunable; code: 0xEC38; onClicked: menu.settings(row.modelData) }
            IconButton { visible: row.modelData.paired && !row.modelData.connected; code: 0xEB41; onClicked: row.modelData.forget() }
        }
    }
}
