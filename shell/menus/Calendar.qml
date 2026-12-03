import QtQuick
import qs.core
import qs.widgets

// The month with its events, and the imported files.
Menu {
    id: menu
    menuWidth: 360
    property string armed: "" // the imported file about to be removed

    title: Config.date(sheet.month, "MMMM yyyy")
    tools: [
        IconButton { code: 0xEC91; visible: sheet.dialog; onClicked: sheet.bring() },
        IconButton { code: 0xEA60; onClicked: sheet.shift-- },
        IconButton { code: 0xEA61; onClicked: sheet.shift++ }
    ]

    Month { id: sheet; bar: menu.bar }

    Repeater {
        model: sheet.imported
        Item {
            id: file
            required property string modelData
            readonly property bool waiting: menu.armed === modelData
            width: parent.width
            height: 22
            Label {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 28
                text: file.waiting ? "Again to remove " + file.modelData : file.modelData
                font.pixelSize: 10
                color: file.waiting ? Theme.error : Theme.faded
            }
            IconButton {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                width: 22; height: 22
                code: 0xEB41
                tint: file.waiting ? Theme.error : Theme.faded
                onClicked: {
                    if (!file.waiting) { menu.armed = file.modelData; return; }
                    menu.armed = "";
                    sheet.forget(file.modelData);
                }
            }
        }
    }
}
