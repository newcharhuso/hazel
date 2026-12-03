import QtQuick
import qs.core
import qs.widgets

Menu {
    id: menu
    title: "Notifications"
    tools: [
        IconButton { code: Store.dnd ? 0xECE9 : 0xEA35; prominent: Store.dnd; onClicked: { Store.dnd = !Store.dnd; Store.save(); } },
        IconButton { code: 0xEB41; onClicked: Notices.clear() }
    ]
    // Looking at the list is reading it.
    Component.onCompleted: Notices.markSeen()
    Label { visible: Notices.history.length === 0; text: "No notifications"; font.pixelSize: 12; color: Theme.faded }
    Repeater {
        model: Notices.history.slice(0, 30)
        Rectangle {
            id: note
            required property var modelData
            width: parent.width
            height: text.implicitHeight + 16
            radius: 10
            color: Theme.alpha(Theme.ink, 0.06)
            border.color: Theme.alpha(Theme.ink, 0.08)
            Column {
                id: text
                x: 10; y: 8
                width: parent.width - 20
                spacing: 2
                Label { width: parent.width; text: note.modelData.app + "  " + Config.time(new Date(note.modelData.ms)); font.pixelSize: 11; color: Theme.faded }
                Label { width: parent.width; text: note.modelData.summary; font.pixelSize: 12 }
                Label {
                    width: parent.width
                    visible: text !== ""
                    text: note.modelData.body.replace(/<[^>]*>/g, "").replace(/\s+/g, " ")
                    wrapMode: Text.Wrap; maximumLineCount: 3
                    font.pixelSize: 11; color: Theme.alpha(Theme.ink, 0.85)
                }
            }
        }
    }
}
