import QtQuick
import Quickshell
import qs.core
import qs.widgets

Menu {
    id: menu
    title: "Session"
    menuWidth: 300
    property string armed: ""
    property int cursor: -1
    Component.onCompleted: forceActiveFocus()
    Keys.onUpPressed: cursor = (cursor <= 0 ? rows.count : cursor) - 1
    Keys.onDownPressed: cursor = (cursor + 1) % rows.count
    Keys.onReturnPressed: if (cursor >= 0) rows.itemAt(cursor).clicked()
    Keys.onEnterPressed: if (cursor >= 0) rows.itemAt(cursor).clicked()
    // A row's number does what clicking it does, so the ones that ask want it twice. A held key counts once.
    Keys.onPressed: event => {
        const n = event.key - Qt.Key_1;
        if (n < 0 || n >= rows.count || event.isAutoRepeat || (event.modifiers & ~Qt.KeypadModifier)) return;
        event.accepted = true;
        cursor = n;
        rows.itemAt(n).clicked();
    }
    Repeater {
        id: rows
        model: [
            { code: 0xEAE2, title: "Lock", cmd: Config.locking() },
            { code: 0xEAF8, title: "Lock and suspend", cmd: Config.locking("--suspend"), confirm: true },
            { code: 0xEBA8, title: "Log out", cmd: ["sh", "-c", "uwsm check is-active >/dev/null 2>&1 && exec uwsm stop; exec hyprctl dispatch 'hl.dsp.exit()'"], confirm: true },
            { code: 0xEB13, title: "Reboot", cmd: ["systemctl", "reboot"], confirm: true },
            { code: 0xEB0D, title: "Shut down", cmd: ["systemctl", "poweroff"], confirm: true }
        ]
        Entry {
            required property var modelData
            required property int index
            code: modelData.code
            title: waiting ? "Again to " + modelData.title.toLowerCase() : modelData.title
            readonly property bool waiting: menu.armed === modelData.title
            selected: waiting || menu.cursor === index
            Label { rightPadding: 6; text: index + 1; font.pixelSize: 11; color: parent.parent.quiet }
            onClicked: {
                if (modelData.confirm && !waiting) { menu.armed = modelData.title; return; }
                Quickshell.execDetached(modelData.cmd);
                menu.bar.close();
            }
        }
    }
}
