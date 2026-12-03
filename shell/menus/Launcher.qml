import QtQuick
import Quickshell
import qs.core
import qs.widgets

Menu {
    id: menu
    title: "Apps"
    property int selected: 0
    readonly property var matches: {
        const q = field.text.trim().toLowerCase();
        const all = [...DesktopEntries.applications.values].filter(e => !e.noDisplay);
        const score = e => {
            const name = e.name.toLowerCase();
            if (name.startsWith(q)) return 0;
            if (name.split(/\s+/).some(w => w.startsWith(q))) return 1;
            if (name.includes(q)) return 2;
            return `${e.genericName} ${e.comment} ${e.keywords}`.toLowerCase().includes(q) ? 3 : 9;
        };
        return all.map(e => [q ? score(e) : 0, e]).filter(p => p[0] < 9)
            .sort((a, b) => a[0] - b[0] || a[1].name.localeCompare(b[1].name)).slice(0, 40).map(p => p[1]);
    }
    onMatchesChanged: selected = 0
    function start(entry) { if (entry) { entry.execute(); bar.close(); } }
    function move(by) {
        if (!matches.length) return;
        selected = (selected + by + matches.length) % matches.length;
        const y = rows.y + selected * 44;
        if (y < view.contentY) view.contentY = selected === 0 ? 0 : y;
        else if (y + 38 > view.contentY + view.height) view.contentY = y + 38 - view.height;
    }
    implicitHeight: 480

    Rectangle {
        width: parent.width; height: 34; radius: 10
        color: Theme.soft
        TextInput {
            id: field
            x: 11; width: parent.width - 22
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.ink; font.family: Theme.font; font.pixelSize: 13
            focus: true
            clip: true
            Component.onCompleted: forceActiveFocus()
            Keys.onUpPressed: menu.move(-1)
            Keys.onDownPressed: menu.move(1)
            Keys.onReturnPressed: menu.start(menu.matches[menu.selected])
            Keys.onEnterPressed: menu.start(menu.matches[menu.selected])
            Keys.onEscapePressed: menu.bar.close()
            Label { visible: field.text === ""; text: "Search apps"; color: Theme.faded; font.pixelSize: 13 }
        }
    }
    Column {
        id: rows
        width: parent.width
        spacing: 6
        Repeater {
            model: menu.matches
            Entry {
                required property var modelData
                required property int index
                height: 38
                icon: Quickshell.iconPath(modelData.icon, true)
                title: modelData.name
                selected: menu.selected === index
                onClicked: menu.start(modelData)
            }
        }
    }
}
