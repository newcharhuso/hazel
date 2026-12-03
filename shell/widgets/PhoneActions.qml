import QtQuick
import qs.core

// The buttons for what a phone offers, a line to send it, and how the last request went.
Column {
    id: root

    required property var link
    property int columns: 3 // at most, in a row
    property int tall: 56
    readonly property var all: ({
        findmyphone: { code: 0xED07, label: "Ring", run: () => link.ask(["--ring"], "Ringing the phone") },
        ping: { code: 0xEB1E, label: "Ping", run: () => link.ask(["--ping"], "Ping sent") },
        clipboard: { code: 0xEA6F, label: "Clipboard", run: () => link.ask(["--send-clipboard"], "Clipboard sent") },
        share: { code: 0xEC91, label: "Send files", run: () => link.open(["/usr/bin/python3", "-I", link.helper, "send", link.phone.id]) },
        sftp: { code: 0xEAAD, label: "Browse", run: () => link.open(["/usr/bin/python3", "-I", link.helper, "browse", link.phone.id]) },
        sms: { code: 0xEAEF, label: "Messages", run: () => link.open(["kdeconnect-sms", "--device", link.phone.id]) },
        lockdevice: { code: 0xEAE2, label: "Lock", run: () => link.ask(["--lock"], "Lock asked for") }
    })
    // Which of them this phone offers. A string, so that the buttons are only made anew when it changes.
    readonly property string offered: Object.keys(all).filter(p => link.has(p) && (p !== "share" || link.dialog)).join(" ")
    readonly property var shown: offered ? offered.split(" ") : []
    // Every row is filled: as few rows as will do, the buttons shared out evenly among them.
    readonly property int lines: Math.max(1, Math.ceil(shown.length / columns))
    readonly property var rows: {
        const out = [];
        for (let i = 0, from = 0; i < lines; i++) {
            const n = Math.floor(shown.length / lines) + (i < shown.length % lines ? 1 : 0);
            out.push(shown.slice(from, from += n));
        }
        return out;
    }
    // The height of what stands under the buttons.
    readonly property real under: (line.visible ? line.height + spacing : 0) + (answer.visible ? answer.height + spacing : 0)
    width: parent ? parent.width : 0
    spacing: 6

    component Action: Rectangle {
        id: button
        property int code: 0
        property string label: ""
        signal clicked
        property int beside: 1 // buttons in its row
        width: (root.width - 6 * (beside - 1)) / beside
        height: root.tall
        radius: 12
        color: Theme.alpha(Theme.ink, area.containsMouse ? 0.13 : 0.07)
        border.width: 1
        border.color: Theme.alpha(Theme.ink, 0.1)
        Column {
            anchors.centerIn: parent
            spacing: 4
            Glyph { anchors.horizontalCenter: parent.horizontalCenter; code: Math.max(button.code, 32); size: 18 }
            Label { anchors.horizontalCenter: parent.horizontalCenter; width: Math.min(implicitWidth, button.width - 4); text: button.label; font.pixelSize: button.width < 90 ? 10 : 11 }
        }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: button.clicked() }
    }

    Column {
        width: parent.width
        spacing: 6
        visible: root.shown.length > 0
        Repeater {
            model: root.rows
            Row {
                id: row
                required property var modelData
                spacing: 6
                Repeater {
                    model: row.modelData
                    Action {
                        required property string modelData
                        beside: row.modelData.length
                        code: root.all[modelData].code
                        label: root.all[modelData].label
                        onClicked: root.all[modelData].run()
                    }
                }
            }
        }
    }
    Field {
        id: line
        visible: root.link.has("share")
        hint: "Send text or a link, then Enter"
        onEntered: text => {
            const link = /^[a-z][a-z0-9+.-]*:\/\/\S+$/i.test(text);
            root.link.ask([link ? "--share" : "--share-text", text], link ? "Link sent" : "Text sent");
        }
    }
    Label {
        id: answer
        width: parent.width
        visible: root.link.said !== ""
        text: root.link.said
        wrapMode: Text.Wrap
        maximumLineCount: 2
        font.pixelSize: 11
        color: root.link.wrong ? Theme.error : Theme.faded
    }
}
