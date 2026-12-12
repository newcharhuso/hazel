import QtQuick
import Quickshell
import qs.core
import qs.widgets

// Applications: a grid by how often they are started, or by name, with the pinned ones first unless that is
// turned off; typing turns it into a ranked list. Right click or Ctrl+P pins here, the corner button or Ctrl+D to the dock.
// Opened from the dock's free cell, a click adds to or takes from the dock.
Menu {
    id: menu
    property bool adding: false
    Component.onCompleted: { adding = bar.menuKind === "dockadd"; Apps.refresh(); }
    title: adding ? "Add to the dock" : "Apps"
    menuWidth: 460
    implicitHeight: 540
    readonly property int columns: 5
    property int selected: 0
    readonly property string query: field.text.trim().toLowerCase()
    readonly property var all: Apps.everything
    // "launcherSort": "name" instead of by use; "launcherPins": false leaves pinned applications in their place.
    readonly property bool byName: Config.values.launcherSort === "name"
    readonly property bool pinsFirst: Config.values.launcherPins !== false
    function used(e) { return byName ? 0 : Store.launches[e.id] ?? 0; }
    function order(a, b) { return used(b) - used(a) || a.name.localeCompare(b.name); }
    readonly property var pinned: adding || !pinsFirst ? [] : Store.pins.map(id => all.find(e => e.id === id)).filter(e => e)
    readonly property var others: all.filter(e => !pinned.includes(e)).sort(order)
    readonly property int dockMark: 0xF704 // in the dock
    readonly property int dockAdd: 0xEA69
    readonly property var matches: {
        const q = query;
        if (!q) return [];
        const score = e => {
            const name = e.name.toLowerCase();
            if (name.startsWith(q)) return 0;
            if (name.split(/\s+/).some(w => w.startsWith(q))) return 1;
            if (name.includes(q)) return 2;
            return `${e.genericName} ${e.comment} ${e.keywords}`.toLowerCase().includes(q) ? 3 : 9;
        };
        return all.map(e => [score(e), e]).filter(p => p[0] < 9)
            .sort((a, b) => a[0] - b[0] || order(a[1], b[1])).slice(0, 40).map(p => p[1]);
    }
    // What the arrows walk through, and in the grid the rows of it: indices into that list.
    readonly property var flat: query ? matches : pinned.concat(others)
    readonly property var lines: {
        const out = [];
        const cut = (from, count) => { for (let i = 0; i < count; i += columns) out.push([...Array(Math.min(columns, count - i)).keys()].map(k => from + i + k)); };
        if (query) matches.forEach((e, i) => out.push([i]));
        else { cut(0, pinned.length); cut(pinned.length, others.length); }
        return out;
    }
    onQueryChanged: { selected = 0; list.contentY = 0; }

    function dock(entry) { if (entry) Apps.toggleEntry(entry); }
    function start(entry) {
        if (!entry) return;
        if (adding) { dock(entry); return; }
        Apps.start(entry);
        bar.close();
    }
    function pin(entry) {
        if (!entry) return;
        if (adding) { dock(entry); return; }
        if (!pinsFirst) return; // nothing would show for it
        Store.pins = Store.pins.includes(entry.id) ? Store.pins.filter(id => id !== entry.id) : Store.pins.concat([entry.id]);
        Store.save();
        selected = Math.max(0, flat.findIndex(e => e.id === entry.id));
    }
    function down(by) {
        const at = lines.findIndex(l => l.includes(selected));
        if (at < 0) return;
        const column = lines[at].indexOf(selected), next = lines[(at + by + lines.length) % lines.length];
        selected = next[Math.min(column, next.length - 1)];
    }
    function along(by) { if (flat.length) selected = (selected + by + flat.length) % flat.length; }
    function reveal(item) {
        if (list.height < item.height) return; // still unfolding: there is nothing to scroll yet
        const y = item.mapToItem(list.contentItem, 0, 0).y;
        if (y < list.contentY) list.contentY = Math.max(0, y - 20);
        else if (y + item.height > list.contentY + list.height) list.contentY = y + item.height - list.height;
    }

    component Cell: Rectangle {
        id: cell
        property var entry: null
        property int at: 0
        readonly property bool current: menu.selected === at
        onCurrentChanged: if (current) menu.reveal(cell)
        width: Math.floor(menu.view.width / menu.columns)
        height: 82
        radius: Theme.round(12)
        color: current ? Theme.alpha(Theme.ink, 0.15) : area.containsMouse ? Theme.soft : "transparent"
        Image {
            id: picture
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 8 }
            width: 38; height: 38; sourceSize: Qt.size(76, 76)
            property bool broken: false // a launcher can name a picture it never wrote
            source: !cell.entry ? "" : broken ? Quickshell.iconPath("application-x-executable") : Apps.picture(cell.entry.icon, "application-x-executable")
            onStatusChanged: if (status === Image.Error) broken = true
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
        Label {
            anchors { top: picture.bottom; topMargin: 4 }
            x: 3; width: parent.width - 6; height: 28
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap; maximumLineCount: 2; lineHeight: Theme.nier ? 0.85 : 0.95 // its font stands taller
            text: cell.entry?.name ?? ""
            font.pixelSize: 10
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: event => event.button === Qt.RightButton ? menu.pin(cell.entry) : menu.start(cell.entry)
        }
        HoverHandler { id: over }
        IconButton {
            readonly property bool docked: Apps.pinOf(cell.entry) !== null
            visible: over.hovered || cell.current || (menu.adding && docked)
            anchors { right: parent.right; top: parent.top; margins: 2 }
            width: 22; height: 22
            code: docked ? menu.dockMark : menu.dockAdd
            tint: docked ? Theme.primary : Theme.faded
            onClicked: menu.dock(cell.entry)
        }
    }
    component Heading: Label { topPadding: 4; leftPadding: 4; font.pixelSize: 11; color: Theme.faded; font.capitalization: Theme.dotted || Theme.own ? Font.AllUppercase : Font.MixedCase; font.letterSpacing: Theme.own ? 1.5 : 0 }

    Rectangle {
        width: parent.width; height: 34; radius: Theme.round(10)
        color: Theme.soft
        TextInput {
            id: field
            x: 11; width: parent.width - 22
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.ink; font.family: Theme.font; font.pixelSize: 13
            focus: true
            clip: true
            Component.onCompleted: forceActiveFocus()
            Keys.onUpPressed: menu.down(-1)
            Keys.onDownPressed: menu.down(1)
            // In the grid the side arrows walk it; in typed text they move the cursor.
            Keys.onLeftPressed: event => { if (text === "") menu.along(-1); else event.accepted = false; }
            Keys.onRightPressed: event => { if (text === "") menu.along(1); else event.accepted = false; }
            Keys.onPressed: event => {
                if (event.key === Qt.Key_P && (event.modifiers & Qt.ControlModifier)) { menu.pin(menu.flat[menu.selected]); event.accepted = true; }
                if (event.key === Qt.Key_D && (event.modifiers & Qt.ControlModifier)) { menu.dock(menu.flat[menu.selected]); event.accepted = true; }
            }
            Keys.onReturnPressed: menu.start(menu.flat[menu.selected])
            Keys.onEnterPressed: menu.start(menu.flat[menu.selected])
            Keys.onEscapePressed: menu.bar.close()
            Label { visible: field.text === ""; text: menu.adding ? "Search apps to add" : "Search apps"; color: Theme.faded; font.pixelSize: 13 }
        }
    }
    Label {
        id: help
        width: parent.width; leftPadding: 4
        text: menu.adding ? "Click an app to add it to the dock, or to take it out" : (menu.pinsFirst ? "Right click pins here · " : "") + "The corner button pins to the dock"
        font.pixelSize: 10; color: Theme.faded
    }
    Flickable {
        id: list
        width: parent.width
        height: Math.max(0, menu.view.height - 46 - help.height)
        contentHeight: shown.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: shown
            width: parent.width
            spacing: 4
            Heading { visible: !menu.query && menu.pinned.length > 0; text: "Pinned" }
            Grid {
                visible: !menu.query
                columns: menu.columns
                Repeater {
                    model: menu.query ? [] : menu.pinned
                    Cell { required property var modelData; required property int index; entry: modelData; at: index }
                }
            }
            Heading { visible: !menu.query && menu.pinned.length > 0; text: "All apps" }
            Grid {
                visible: !menu.query
                columns: menu.columns
                Repeater {
                    model: menu.query ? [] : menu.others
                    Cell { required property var modelData; required property int index; entry: modelData; at: menu.pinned.length + index }
                }
            }
            Column {
                width: parent.width
                spacing: 6
                visible: menu.query !== ""
                Repeater {
                    model: menu.matches
                    Entry {
                        id: match
                        required property var modelData
                        required property int index
                        readonly property bool current: menu.selected === index
                        onCurrentChanged: if (current) menu.reveal(match)
                        height: 38
                        icon: Apps.picture(modelData.icon, "")
                        title: modelData.name
                        selected: current
                        onClicked: menu.start(modelData)
                        IconButton { visible: !menu.adding && menu.pinsFirst && (match.current || Store.pins.includes(match.modelData.id)); code: Store.pins.includes(match.modelData.id) ? 0xF68D : 0xEC9C; onClicked: menu.pin(match.modelData) }
                        IconButton {
                            readonly property bool docked: Apps.pinOf(match.modelData) !== null
                            visible: match.current || docked
                            code: docked ? menu.dockMark : menu.dockAdd
                            tint: docked ? Theme.primary : Theme.ink
                            onClicked: menu.dock(match.modelData)
                        }
                    }
                }
                Label { visible: menu.matches.length === 0; text: "No application matches"; font.pixelSize: 12; color: Theme.faded }
            }
        }
    }
}
