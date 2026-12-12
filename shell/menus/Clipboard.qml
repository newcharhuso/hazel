import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.widgets

// The history kept by clip.py (see systemd/hazel-clipboard.service).
Menu {
    id: menu
    title: "Clipboard"
    menuWidth: 360
    implicitHeight: 480
    property var entries: []
    property int selected: 0
    property bool clearing: false
    readonly property string script: System.scripts + "clip.py"
    readonly property var matches: entries.filter(e => (e.kind === "image" ? "image" : e.preview).toLowerCase().includes(field.text.toLowerCase())).slice(0, 40)
    onMatchesChanged: selected = Math.max(0, Math.min(selected, matches.length - 1))

    function run(args) { action.exec(["/usr/bin/python3", "-I", script].concat(args)); }
    function take(e) { if (e) { Quickshell.execDetached(["/usr/bin/python3", "-I", script, "copy", e.id]); bar.close(); } }
    function move(by) {
        if (!matches.length) return;
        selected = (selected + by + matches.length) % matches.length;
        const item = list.itemAt(selected), y = rows.y + item.y;
        if (y < view.contentY) view.contentY = selected === 0 ? 0 : y;
        else if (y + item.height > view.contentY + view.height) view.contentY = y + item.height - view.height;
    }
    Process {
        id: load
        running: true
        command: ["/usr/bin/python3", "-I", menu.script, "list"]
        stdout: StdioCollector { onStreamFinished: { try { menu.entries = JSON.parse(text); } catch (e) {} } }
    }
    Process { id: action; onExited: load.running = true }

    tools: [ IconButton {
        label: menu.clearing ? "Click again to clear" : "Clear"
        onClicked: { if (menu.clearing) menu.run(["clear"]); menu.clearing = !menu.clearing; }
    } ]

    Rectangle {
        width: parent.width; height: 34; radius: Theme.round(10)
        color: Theme.soft
        TextInput {
            id: field
            x: 11; width: parent.width - 22
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.ink; font.family: Theme.font; font.pixelSize: 13
            focus: true
            clip: true
            Component.onCompleted: forceActiveFocus()
            Keys.onUpPressed: menu.move(-1)
            Keys.onDownPressed: menu.move(1)
            Keys.onReturnPressed: menu.take(menu.matches[menu.selected])
            Keys.onEnterPressed: menu.take(menu.matches[menu.selected])
            Keys.onEscapePressed: menu.bar.close()
            Label { visible: field.text === ""; text: "Search"; color: Theme.faded; font.pixelSize: 13 }
        }
    }
    Label { visible: menu.matches.length === 0; text: "Nothing copied yet"; font.pixelSize: 12; color: Theme.faded }
    Column {
        id: rows
        width: parent.width
        spacing: 6
        Repeater {
            id: list
            model: menu.matches
            Entry {
                id: row
                required property var modelData
                required property int index
                readonly property bool picture: modelData.kind === "image"
                height: picture ? 76 : 38
                title: picture ? "" : modelData.preview
                selected: menu.selected === index
                onClicked: menu.take(modelData)
                IconButton { code: 0xEB55; onClicked: menu.run(["delete", row.modelData.id]) }
                Image {
                    parent: row
                    visible: row.picture
                    x: 10; y: 8; height: 60; width: row.width - 56
                    fillMode: Image.PreserveAspectFit
                    horizontalAlignment: Image.AlignLeft
                    source: row.picture ? "file://" + row.modelData.file : ""
                    sourceSize.height: 120
                    asynchronous: true
                }
            }
        }
    }
}
