import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.widgets

// A reachable KDE Connect device: how it is, what can be done with it, and what it is showing.
Menu {
    id: menu
    title: "Phone"
    menuWidth: 380
    tools: [ IconButton { code: 0xEB20; onClicked: menu.open(["kdeconnect-app"]) } ]

    property var devices: []
    property bool dialog: false
    property bool loaded: false
    property string chosen: ""
    readonly property var phone: devices.find(d => d.id === chosen) ?? devices[0] ?? null
    property string said: ""
    property bool wrong: false
    property string answering: "" // the notification being replied to
    readonly property string helper: Quickshell.shellDir + "/phone.py"
    function has(plugin) { return phone?.plugins.includes(plugin) ?? false; }

    Process {
        id: look
        running: true
        command: ["/usr/bin/python3", "-I", menu.helper]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const state = JSON.parse(text);
                    // Left alone while a reply is being typed, so that the field is not rebuilt.
                    if (menu.answering === "") menu.devices = state.devices;
                    menu.dialog = state.dialog;
                } catch (e) { console.warn("Phone:", e); }
                menu.loaded = true;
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
            menu.wrong = code !== 0;
            menu.said = code === 0 ? done : "That did not work. " + (complaint.text.trim().split("\n").pop() ?? "");
            look.running = true;
        }
    }
    // One that opens a window of its own: the menu gets out of its way.
    function open(args) { Quickshell.execDetached(args); bar.close(); }

    component Action: Rectangle {
        id: button
        property int code: 0
        property string label: ""
        signal clicked
        width: Math.floor((menu.width - 12) / 3)
        height: 56
        radius: 12
        color: Theme.alpha(Theme.ink, area.containsMouse ? 0.13 : 0.07)
        border.width: 1
        border.color: Theme.alpha(Theme.ink, 0.1)
        Column {
            anchors.centerIn: parent
            spacing: 4
            Glyph { anchors.horizontalCenter: parent.horizontalCenter; code: Math.max(button.code, 32); size: 18 }
            Label { anchors.horizontalCenter: parent.horizontalCenter; text: button.label; font.pixelSize: 11 }
        }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: button.clicked() }
    }
    component Field: Rectangle {
        id: field
        property string hint: ""
        signal entered(string text)
        signal abandoned
        function grab() { input.forceActiveFocus(); }
        width: parent.width; height: 34; radius: 10; color: Theme.soft
        TextInput {
            id: input
            x: 11; width: parent.width - 22
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.ink; font.family: Theme.font; font.pixelSize: 12
            clip: true
            onAccepted: if (text.trim()) { field.entered(text.trim()); text = ""; }
            Keys.onEscapePressed: { text = ""; focus = false; field.abandoned(); }
            Label { visible: input.text === ""; text: field.hint; font.pixelSize: 12; color: Theme.faded }
        }
    }

    Entry {
        visible: menu.loaded && !menu.phone
        code: 0xEA8A
        title: "No phone reachable"
        detail: "Open KDE Connect on the phone, on the same network"
    }
    Repeater {
        model: menu.devices.length > 1 ? menu.devices : []
        Entry {
            required property var modelData
            code: 0xEA8A
            title: modelData.name
            selected: menu.phone?.id === modelData.id
            onClicked: menu.chosen = modelData.id
        }
    }

    Column {
        width: parent.width
        spacing: 6
        visible: menu.phone !== null
        Label { width: parent.width; text: menu.phone?.name ?? "" }
        Label {
            width: parent.width
            font.pixelSize: 11; color: Theme.faded
            text: {
                const p = menu.phone;
                if (!p) return "";
                const parts = [];
                if (p.battery >= 0) parts.push("Battery " + p.battery + "%" + (p.charging ? ", charging" : ""));
                if (p.network && p.strength >= 0) parts.push(p.network + " signal " + p.strength + "/4");
                return parts.join("  ·  ") || "Connected";
            }
        }
        Level {
            width: parent.width
            visible: (menu.phone?.battery ?? -1) >= 0
            value: (menu.phone?.battery ?? 0) / 100
            fill: (menu.phone?.battery ?? 100) <= 20 && !(menu.phone?.charging ?? false) ? Theme.error : Theme.primary
        }
    }

    Flow {
        width: parent.width
        spacing: 6
        visible: menu.phone !== null
        Action { visible: menu.has("findmyphone"); code: 0xED07; label: "Ring"; onClicked: menu.ask(["--ring"], "Ringing the phone") }
        Action { visible: menu.has("ping"); code: 0xEB1E; label: "Ping"; onClicked: menu.ask(["--ping"], "Ping sent") }
        Action { visible: menu.has("clipboard"); code: 0xEA6F; label: "Clipboard"; onClicked: menu.ask(["--send-clipboard"], "Clipboard sent") }
        Action { visible: menu.has("share") && menu.dialog; code: 0xEC91; label: "Send files"; onClicked: menu.open(["/usr/bin/python3", "-I", menu.helper, "send", menu.phone.id]) }
        Action { visible: menu.has("sftp"); code: 0xEAAD; label: "Browse"; onClicked: menu.open(["/usr/bin/python3", "-I", menu.helper, "browse", menu.phone.id]) }
        Action { visible: menu.has("sms"); code: 0xEAEF; label: "Messages"; onClicked: menu.open(["kdeconnect-sms", "--device", menu.phone.id]) }
        Action { visible: menu.has("lockdevice"); code: 0xEAE2; label: "Lock"; onClicked: menu.ask(["--lock"], "Lock asked for") }
    }

    Field {
        visible: menu.has("share")
        hint: "Send text or a link, then Enter"
        onEntered: text => {
            const link = /^[a-z][a-z0-9+.-]*:\/\/\S+$/i.test(text);
            menu.ask([link ? "--share" : "--share-text", text], link ? "Link sent" : "Text sent");
        }
    }
    Label {
        width: parent.width
        visible: menu.said !== ""
        text: menu.said
        wrapMode: Text.Wrap
        font.pixelSize: 11
        color: menu.wrong ? Theme.error : Theme.faded
    }

    Label { topPadding: 4; visible: menu.has("notifications"); text: (menu.phone?.notifications.length ?? 0) ? "On the phone" : "No notifications on the phone"; font.pixelSize: 11; color: Theme.faded }
    Repeater {
        model: menu.phone?.notifications ?? []
        Column {
            id: note
            required property var modelData
            width: parent.width
            spacing: 4
            Entry {
                height: 48
                title: note.modelData.title || note.modelData.app
                detail: (note.modelData.title ? note.modelData.app + " · " : "") + note.modelData.text.replace(/\s+/g, " ")
                onClicked: if (note.modelData.reply) { menu.answering = menu.answering === note.modelData.id ? "" : note.modelData.id; if (menu.answering) reply.grab(); }
                IconButton { visible: note.modelData.reply !== ""; code: 0xEB77; onClicked: { menu.answering = note.modelData.id; reply.grab(); } }
                IconButton { visible: note.modelData.dismissable; code: 0xEB55; onClicked: menu.tool(["dismiss", menu.phone.id, note.modelData.id], "Cleared on the phone") }
            }
            Field {
                id: reply
                visible: menu.answering === note.modelData.id
                hint: "Reply, then Enter"
                onEntered: text => { menu.answering = ""; menu.tool(["reply", menu.phone.id, note.modelData.reply, text], "Reply sent"); }
                onAbandoned: menu.answering = ""
            }
        }
    }
}
