import QtQuick
import qs.core

// What a live notification offers: its own buttons, and a line to answer it where the sender takes one.
Column {
    id: root

    property var note: null // the live notification; null once it is gone
    property bool replying: false
    readonly property bool answerable: note?.hasInlineReply ?? false
    readonly property var buttons: Notices.buttons(note)
    signal replyAsked
    signal replyDropped
    signal acted

    visible: answerable || buttons.length > 0
    spacing: 4

    onReplyingChanged: if (replying) field.grab()

    Flow {
        width: parent.width
        spacing: 4
        IconButton {
            visible: root.answerable && !root.replying
            code: 0xEB77
            label: "Reply"
            color: Theme.soft
            onClicked: root.replyAsked()
        }
        Repeater {
            model: root.buttons
            IconButton {
                required property var modelData
                label: modelData.text
                color: Theme.soft
                onClicked: { modelData.invoke(); root.acted(); }
            }
        }
    }
    Field {
        id: field
        visible: root.answerable && root.replying
        hint: root.note?.inlineReplyPlaceholder || "Reply, then Enter"
        onEntered: text => { root.note.sendInlineReply(text); root.acted(); }
        onAbandoned: root.replyDropped()
    }
}
