import QtQuick
import Quickshell
import Quickshell.Io
import qs.core

// The reachable KDE Connect devices, looked at while someone shows them, and what can be asked of one.
Item {
    id: root

    required property var bar
    property var devices: []
    property bool dialog: false
    property bool loaded: false
    property bool holding: false // keeps the devices as they are, so a field being typed in is not rebuilt
    property string chosen: ""
    readonly property var phone: devices.find(d => d.id === chosen) ?? devices[0] ?? null
    property string said: ""
    property bool wrong: false
    readonly property string helper: Quickshell.shellDir + "/phone.py"
    readonly property string summary: {
        const p = phone;
        if (!p) return "";
        const parts = [];
        if (p.battery >= 0) parts.push("Battery " + p.battery + "%" + (p.charging ? ", charging" : ""));
        if (p.network && p.strength >= 0) parts.push(p.network + " signal " + p.strength + "/4");
        return parts.join("  ·  ") || "Connected";
    }
    function has(plugin) { return phone?.plugins.includes(plugin) ?? false; }

    Process {
        id: look
        running: true
        command: ["/usr/bin/python3", "-I", root.helper]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const state = JSON.parse(text);
                    if (!root.holding) root.devices = state.devices;
                    root.dialog = state.dialog;
                } catch (e) { console.warn("Phone:", e); }
                root.loaded = true;
            }
        }
    }
    Timer { interval: 4000; running: true; repeat: true; onTriggered: look.running = true }

    // An action that stays in the menu and says how it went.
    function act(args, done) {
        if (action.running || !phone) return;
        action.done = done;
        said = "";
        action.exec(args);
    }
    function ask(flags, done) { act(["kdeconnect-cli", "-d", phone.id].concat(flags), done); }
    function tool(args, done) { act(["/usr/bin/python3", "-I", helper].concat(args), done); }
    Process {
        id: action
        property string done: ""
        stderr: StdioCollector { id: complaint }
        onExited: code => {
            root.wrong = code !== 0;
            root.said = code === 0 ? done : "That did not work. " + (complaint.text.trim().split("\n").pop() ?? "");
            look.running = true;
        }
    }
    // The text messages take the whole menu, with a way back to where they were asked for.
    function messages() { bar.open("messages", bar.menuCard, { device: phone.id, from: bar.menuKind }); }
    // One that opens a window of its own: the menu gets out of its way.
    function open(args) { Quickshell.execDetached(args); bar.close(); }
}
