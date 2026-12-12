import QtQuick
import Quickshell
import qs.core
import qs.widgets

// A reachable KDE Connect device: how it is, what can be done with it, and what it is showing.
Menu {
    id: menu
    property bool embedded: false // on the desktop as a widget, which has its own title and buttons
    title: embedded ? "" : "Phone"
    menuWidth: 380
    tools: [ IconButton { visible: !menu.embedded; code: 0xEB20; onClicked: link.open(["kdeconnect-app"]) } ]

    property string answering: "" // the notification that is open: shown in full, and answered
    readonly property var phone: link.phone
    function has(plugin) { return link.has(plugin); }

    PhoneLink { id: link; bar: menu.bar; holding: menu.answering !== "" }

    Entry {
        visible: link.loaded && !menu.phone
        code: 0xEA8A
        title: "No phone reachable"
        detail: "Open KDE Connect on the phone, on the same network"
    }
    Repeater {
        model: link.devices.length > 1 ? link.devices : []
        Entry {
            required property var modelData
            code: 0xEA8A
            title: modelData.name
            selected: menu.phone?.id === modelData.id
            onClicked: link.chosen = modelData.id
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
            text: link.summary
        }
        Level {
            width: parent.width
            visible: (menu.phone?.battery ?? -1) >= 0
            value: (menu.phone?.battery ?? 0) / 100
            fill: (menu.phone?.battery ?? 100) <= 20 && !(menu.phone?.charging ?? false) ? Theme.error : Theme.primary
        }
    }

    PhoneActions { link: link; visible: menu.phone !== null }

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
                selected: menu.answering === note.modelData.id
                onClicked: { menu.answering = menu.answering === note.modelData.id ? "" : note.modelData.id; if (menu.answering && note.modelData.reply) reply.grab(); }
                IconButton { visible: note.modelData.reply !== ""; code: 0xEB77; onClicked: { menu.answering = note.modelData.id; reply.grab(); } }
                IconButton { visible: note.modelData.dismissable; code: 0xEB55; onClicked: link.tool(["dismiss", menu.phone.id, note.modelData.id], "Cleared on the phone") }
            }
            Rectangle {
                visible: menu.answering === note.modelData.id
                width: parent.width
                height: whole.implicitHeight + 16
                radius: Theme.round(10)
                color: Theme.alpha(Theme.ink, 0.04)
                Label {
                    id: whole
                    x: 11; y: 8
                    width: parent.width - 22
                    text: note.modelData.text
                    wrapMode: Text.Wrap
                    maximumLineCount: 20
                    font.pixelSize: 11
                }
            }
            Field {
                id: reply
                visible: menu.answering === note.modelData.id && note.modelData.reply !== ""
                hint: "Reply, then Enter"
                onEntered: text => { menu.answering = ""; link.tool(["reply", menu.phone.id, note.modelData.reply, text], "Reply sent"); }
                onAbandoned: menu.answering = ""
            }
        }
    }
}
