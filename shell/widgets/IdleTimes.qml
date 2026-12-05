import QtQuick
import qs.core

// When an idle computer dims, locks, turns its screens off and suspends. Applies to every screen.
Column {
    id: root
    spacing: 4

    readonly property var steps: [0, 30, 60, 120, 180, 240, 300, 360, 420, 480, 600, 900, 1200, 1800, 2700, 3600, 5400, 7200, 10800]
    readonly property var levels: [0.1, 0.2, 0.3, 0.35, 0.4, 0.5, 0.6, 0.7, 0.8]
    function after(seconds) {
        if (seconds === 0) return "Never";
        const h = Math.floor(seconds / 3600), m = Math.floor(seconds % 3600 / 60), s = Math.round(seconds % 60);
        return [h ? h + " h" : "", m ? m + " min" : "", s ? s + " s" : ""].filter(x => x).join(" ");
    }
    function next(list, now, way) {
        const found = way > 0 ? list.find(v => v > now + 0.001) : list.slice().reverse().find(v => v < now - 0.001);
        return found ?? now;
    }
    // Orders that leave a step without effect, or surprise.
    readonly property string warning: {
        const dim = Idle.value("dim"), lock = Idle.value("lock"), off = Idle.value("screenOff"), sleep = Idle.value("suspend");
        if (dim && off && dim >= off) return "The screens turn off before they would dim.";
        if (dim && lock && dim >= lock) return "The screen locks before it dims.";
        if (sleep && sleep <= Math.max(dim, lock, off)) return "The computer suspends before the other steps are over.";
        return "";
    }

    Label { text: "When idle, on all screens"; font.pixelSize: 12 }
    Repeater {
        model: [
            { name: "dim", title: "Dim after" },
            { name: "dimLevel", title: "Dim to" },
            { name: "lock", title: "Lock after" },
            { name: "screenOff", title: "Screens off after" },
            { name: "suspend", title: "Suspend after" }
        ]
        Item {
            id: row
            required property var modelData
            readonly property bool share: modelData.name === "dimLevel"
            readonly property var list: share ? root.levels : root.steps
            readonly property real now: share ? Idle.dimLevel : Idle.value(modelData.name)
            width: root.width
            height: 28
            Label { anchors.verticalCenter: parent.verticalCenter; text: row.modelData.title; font.pixelSize: 12; color: Theme.faded }
            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                IconButton { code: 0xEAF2; enabled: root.next(row.list, row.now, -1) !== row.now; onClicked: Idle.choose(row.modelData.name, root.next(row.list, row.now, -1)) }
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 92
                    horizontalAlignment: Text.AlignHCenter
                    text: row.share ? Math.round(row.now * 100) + "%" : root.after(row.now)
                    font.pixelSize: 12
                }
                IconButton { code: 0xEB0B; enabled: root.next(row.list, row.now, 1) !== row.now; onClicked: Idle.choose(row.modelData.name, root.next(row.list, row.now, 1)) }
            }
        }
    }
    Label {
        width: parent.width
        visible: text !== ""
        wrapMode: Text.Wrap; font.pixelSize: 11
        color: Idle.caffeine ? Theme.faded : Theme.error
        text: Idle.caffeine ? "Keep awake is on, so none of this happens now." : root.warning
    }
}
