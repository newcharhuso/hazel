import QtQuick
import Quickshell
import qs.core
import qs.widgets

Menu {
    id: menu
    title: "Notifications"
    tools: [
        IconButton { code: Store.dnd ? 0xECE9 : 0xEA35; prominent: Store.dnd; onClicked: { Store.dnd = !Store.dnd; Store.save(); } },
        IconButton { code: 0xEB41; onClicked: Notices.clear() }
    ]
    property string answering: "" // the entry being replied to
    // Looking at the list is reading it.
    Component.onCompleted: Notices.markSeen()
    Label { visible: Notices.history.length === 0; text: "No notifications"; font.pixelSize: 12; color: Theme.faded }
    Repeater {
        // By key, so that a new arrival does not rebuild the entry being typed into.
        model: ScriptModel { values: Notices.history.slice(0, 30); objectProp: "key" }
        Rectangle {
            id: entry
            required property var modelData
            readonly property var live: Notices.live(modelData.key) // null once it can no longer be acted on
            readonly property var opener: Notices.opener(live)
            width: parent.width
            height: text.implicitHeight + 16
            radius: Theme.round(10)
            color: Theme.alpha(Theme.ink, opener && area.containsMouse ? 0.11 : 0.06)
            border.color: Theme.alpha(Theme.ink, 0.08)
            MouseArea {
                id: area
                anchors.fill: parent
                enabled: entry.opener !== null
                hoverEnabled: true
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: { entry.opener.invoke(); menu.bar.close(); }
            }
            Column {
                id: text
                x: 10; y: 8
                width: parent.width - 20
                spacing: 2
                Label { width: parent.width; text: entry.modelData.app + "  " + Config.time(new Date(entry.modelData.ms)); font.pixelSize: 11; color: Theme.faded }
                Label { width: parent.width; text: entry.modelData.summary; font.pixelSize: 12 }
                Label {
                    width: parent.width
                    visible: text !== ""
                    text: Notices.plain(entry.modelData.body).replace(/\s+/g, " ")
                    wrapMode: Text.Wrap; maximumLineCount: 3
                    font.pixelSize: 11; color: Theme.alpha(Theme.ink, 0.85)
                }
                NoticeActions {
                    width: parent.width
                    note: entry.live
                    replying: menu.answering === entry.modelData.key
                    onReplyAsked: menu.answering = entry.modelData.key
                    onReplyDropped: menu.answering = ""
                    onActed: menu.answering = ""
                }
            }
        }
    }
}
