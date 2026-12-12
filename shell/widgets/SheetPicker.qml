import QtQuick
import Quickshell
import Quickshell.Io
import qs.core

// Choosing a Google Sheet for the desktop: first the key Hazel signs in with, then the sheets shared with it.
DeskFrame {
    id: card

    signal chosen(string id)
    property var state: null // what gsheet.py last said
    property bool copied: false
    property bool editing: false // the link box is open and needs the keyboard
    property string refusal: "" // why the last link was not taken
    function leave() { editing = false; refusal = ""; }

    title: "Google Sheet"
    tools: [ IconButton { visible: card.email !== ""; code: 0xEB13; onClicked: card.ask(["shared"]) } ]

    readonly property string email: state?.email ?? ""
    function ask(command) {
        if (helper.running) return;
        helper.command = ["python3", Quickshell.shellDir + "/gsheet.py"].concat(command);
        helper.running = true;
    }
    Process {
        id: helper
        stdout: StdioCollector {
            onStreamFinished: {
                let reply;
                try { reply = JSON.parse(text); } catch (e) { reply = { email: card.email, error: "Google could not be asked." }; }
                const first = reply.email && reply.sheets === undefined && reply.error === undefined;
                // A key that was not taken leaves the one in use.
                card.state = reply.email === undefined ? Object.assign({}, card.state, reply) : reply;
                if (first) Qt.callLater(card.ask, ["shared"]);
            }
        }
    }
    Component.onCompleted: ask(["status"])
    // The link goes by stdin, not where other programs could read it.
    Process {
        id: opener
        command: ["python3", Quickshell.shellDir + "/gsheet.py", "link"]
        stdinEnabled: true
        onStarted: write(field.text.replace(/\s+/g, "") + "\n")
        stdout: StdioCollector {
            onStreamFinished: {
                let reply;
                try { reply = JSON.parse(text); } catch (e) { reply = { error: "Google could not be asked." }; }
                card.refusal = reply.error ?? "";
                if (reply.id) { card.leave(); card.chosen(reply.id); }
            }
        }
    }
    function add() {
        if (opener.running || !field.text.trim()) return;
        refusal = "";
        opener.running = true;
    }
    // A sheet shared just now shows up by itself.
    Timer { interval: 15000; repeat: true; running: card.email !== ""; onTriggered: card.ask(["shared"]) }
    Process {
        id: copier
        command: ["wl-copy", "--", card.email]
        onExited: code => card.copied = code === 0
    }

    Column {
        id: top
        x: 6; width: parent.width - 12
        spacing: 8
        Label {
            visible: card.state !== null && !card.email
            width: parent.width; wrapMode: Text.Wrap
            text: "Hazel signs in with a key of its own and sees only the sheets you share with it. Make a service account in Google Cloud, download its JSON key, and choose that file here."
            font.pixelSize: 12
        }
        Row {
            visible: card.state !== null && !card.email
            spacing: 6
            IconButton { prominent: true; label: "Choose key file…"; onClicked: Desk.choose("key", file => card.ask(["setup", file])) }
            IconButton { outline: true; label: "How to get one"; onClicked: Quickshell.execDetached(["xdg-open", "https://github.com/newcharhuso/hazel/blob/main/docs/details.md#google-sheets"]) }
        }
        Label { visible: card.email !== ""; text: "Share a sheet with this address:"; font.pixelSize: 11; color: Theme.faded }
        Item {
            visible: card.email !== ""
            width: parent.width; height: 28
            Label { anchors { left: parent.left; right: copy.left; rightMargin: 6; verticalCenter: parent.verticalCenter } text: card.email; elide: Text.ElideMiddle; font.pixelSize: 12 }
            IconButton { id: copy; anchors.right: parent.right; outline: true; label: card.copied ? "Copied" : "Copy"; onClicked: copier.running = true }
        }
        Label {
            visible: text !== ""
            width: parent.width; wrapMode: Text.Wrap
            text: card.state?.error ?? (card.state === null ? "…" : card.state.sheets?.length === 0 ? "Nothing is shared with it yet." : "")
            font.pixelSize: 11; color: card.state?.error ? Theme.error : Theme.faded
        }
    }
    ListView {
        anchors { left: parent.left; right: parent.right; top: top.bottom; topMargin: 6; bottom: foot.top; bottomMargin: 4 }
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: card.state?.sheets ?? []
        delegate: Rectangle {
            id: line
            required property var modelData
            width: ListView.view.width; height: 28; radius: Theme.round(7)
            color: over.containsMouse ? Theme.soft : "transparent"
            Label { x: 8; width: parent.width - 16; anchors.verticalCenter: parent.verticalCenter; text: line.modelData.name; elide: Text.ElideRight; font.pixelSize: 12 }
            MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: card.chosen(line.modelData.id) }
        }
    }
    Column {
        id: foot
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
        visible: card.email !== ""
        spacing: 4
        Label {
            x: 6; width: parent.width - 12; wrapMode: Text.Wrap
            visible: card.refusal !== ""
            text: card.refusal
            font.pixelSize: 11; color: Theme.error
        }
        Item {
            width: parent.width; height: 28
            IconButton { visible: !card.editing; label: "Remove key"; onClicked: { card.copied = false; card.ask(["forget"]); } }
            IconButton {
                visible: !card.editing
                anchors { right: parent.right; rightMargin: 14 }
                outline: true
                label: "Add from link"
                onClicked: { card.editing = true; field.text = ""; field.forceActiveFocus(); }
            }
            Rectangle {
                visible: card.editing
                anchors { left: parent.left; right: confirm.left; rightMargin: 6; top: parent.top; bottom: parent.bottom }
                radius: Theme.round(9); color: Theme.surface
                border.width: 1; border.color: Theme.primary
                TextInput {
                    id: field
                    anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    selectByMouse: true
                    color: Theme.ink; font.family: Theme.font; font.pixelSize: 12
                    Keys.onReturnPressed: card.add()
                    Keys.onEnterPressed: card.add()
                    Keys.onEscapePressed: card.leave()
                    Label { anchors.verticalCenter: parent.verticalCenter; visible: !field.text; text: "Paste the sheet's link"; font.pixelSize: 12; color: Theme.faded }
                }
            }
            IconButton {
                id: confirm
                visible: card.editing
                anchors { right: parent.right; rightMargin: 14 }
                prominent: true
                enabled: !opener.running
                label: opener.running ? "…" : "Add"
                onClicked: card.add()
            }
        }
    }
}
