import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.widgets

// The first reachable KDE Connect device.
Menu {
    id: menu
    title: "Phone"
    menuWidth: 300
    property bool loaded: false
    property string name: ""
    property string device: ""
    property int battery: -1
    Process {
        running: true
        command: ["sh", "-c", "kdeconnect-cli -a --id-name-only 2>/dev/null | head -1; id=$(kdeconnect-cli -a --id-only 2>/dev/null | head -1); [ -n \"$id\" ] && busctl --user get-property org.kde.kdeconnect /modules/kdeconnect/devices/$id/battery org.kde.kdeconnect.device.battery charge 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                const found = /^(\S+) (.+)$/.exec(lines[0]);
                menu.device = found ? found[1] : "";
                menu.name = found ? found[2] : "";
                menu.battery = Number(/^i (\d+)/.exec(lines[1] ?? "")?.[1] ?? -1);
                menu.loaded = true;
            }
        }
    }
    Entry {
        visible: menu.loaded
        code: 0xEA8A
        title: menu.name || "No phone reachable"
        detail: menu.device ? "Connected" + (menu.battery >= 0 ? " · battery " + menu.battery + "%" : "") : ""
        selected: menu.device !== ""
    }
    Repeater {
        model: menu.device ? [
            { code: 0xED07, title: "Ring phone", flag: "--ring" },
            { code: 0xEB1E, title: "Send ping", flag: "--ping" },
            { code: 0xEA6F, title: "Send clipboard", flag: "--send-clipboard" }
        ] : []
        Entry {
            required property var modelData
            code: modelData.code
            title: modelData.title
            onClicked: { Quickshell.execDetached(["kdeconnect-cli", "-d", menu.device, modelData.flag]); menu.bar.close(); }
        }
    }
}
