import QtQuick
import Quickshell
import qs.core
import qs.menus

// The phone menu (KDE Connect: battery, actions, the phone's notifications) as a widget on the desktop.
// Resizable like the others; the text messages still open in the sidebar, as the menu has no room for them here.
DeskFrame {
    id: card

    readonly property bool editing: phone.answering !== "" // a reply is being written and needs the keyboard
    function leave() { phone.answering = ""; }

    // The desktop hides the widget while there is no phone to show (it keeps looking, and brings it back).
    readonly property bool present: phone.phone !== null
    title: "Phone"
    minWidth: 300
    minHeight: 200

    tools: [ IconButton { code: 0xEB20; onClicked: Quickshell.execDetached(["kdeconnect-app"]) } ]

    // What the menu asks of the sidebar: nothing to close here, and messages go to the sidebar's own menu.
    QtObject {
        id: standIn
        readonly property var menuCard: null
        readonly property string menuKind: ""
        function close() {}
        function open(kind) { if (kind === "messages") Quickshell.execDetached([Quickshell.shellDir + "/hazel", "menu", "messages"]); }
    }
    Phone {
        id: phone
        anchors.fill: parent
        bar: standIn
        embedded: true
    }
}
