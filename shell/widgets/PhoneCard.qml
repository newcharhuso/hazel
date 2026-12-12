import QtQuick
import qs.core

// The phone in a panel of a given height: who it is, then its buttons, which take up the room there is.
// Notifications are only counted here; they are read in the full menu.
Rectangle {
    id: root

    required property var bar
    signal expand
    readonly property var phone: link.phone
    readonly property int waiting: phone?.notifications.length ?? 0
    readonly property int lines: actions.lines
    // What it needs with its buttons at their lowest.
    readonly property int least: 40 + lines * 50 + 40 + 16
    radius: Theme.round(12)
    color: Theme.alpha(Theme.ink, 0.04)
    border.width: 1
    border.color: Theme.alpha(Theme.ink, 0.08)
    clip: true

    PhoneLink { id: link; bar: root.bar }

    Column {
        anchors.centerIn: parent
        width: parent.width - 28
        visible: link.loaded && !root.phone
        spacing: 6
        Glyph { anchors.horizontalCenter: parent.horizontalCenter; code: 0xEA8A; size: 24; color: Theme.faded }
        Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "No phone reachable"; font.pixelSize: 12 }
        Label { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: "Open KDE Connect on the phone, on the same network"; font.pixelSize: 10; color: Theme.faded }
    }

    Column {
        x: 8; y: 8
        width: parent.width - 16
        spacing: 6
        visible: root.phone !== null
        Item {
            width: parent.width
            height: 34
            Glyph { id: mark; x: 3; anchors.verticalCenter: parent.verticalCenter; code: 0xEA8A; size: 18; color: Theme.primary }
            Column {
                x: 28
                width: parent.width - x - more.width - 6
                anchors.verticalCenter: parent.verticalCenter
                Label { width: parent.width; text: root.phone?.name ?? ""; font.pixelSize: 12 }
                Label {
                    width: parent.width
                    text: {
                        const p = root.phone, parts = [];
                        if (!p) return "";
                        if (p.battery >= 0) parts.push(p.battery + "%" + (p.charging ? " charging" : ""));
                        if (p.network && p.strength >= 0) parts.push(p.network + " " + p.strength + "/4");
                        if (root.waiting) parts.push(root.waiting + " notification" + (root.waiting > 1 ? "s" : ""));
                        return parts.join(" · ") || "Connected";
                    }
                    font.pixelSize: 10; color: Theme.faded
                }
            }
            IconButton { id: more; anchors { right: parent.right; verticalCenter: parent.verticalCenter } code: 0xEA28; onClicked: root.expand() }
        }
        PhoneActions {
            id: actions
            link: link
            columns: 4
            // The buttons take whatever height the header and the line under them leave.
            tall: Math.max(44, Math.floor((root.height - 16 - 34 - 6 - under - 6 * (lines - 1)) / lines))
        }
    }
}
