import QtQuick
import Quickshell
import Quickshell.Io
import qs.core

// A CSV or Excel file, or a Google Sheet ("gsheet:ID"), as a table on the desktop. Wheel scrolls, Shift+wheel scrolls
// sideways, Ctrl+wheel zooms; the file is read again when it changes. A click on a row opens it to show all its text,
// another closes it. Booleans are tickboxes, ticked by a click. A double click edits a cell (Enter saves, Tab goes on,
// Esc leaves it), a right click inserts and deletes rows and columns. The table shows a change only once the file holds
// it.
DeskFrame {
    id: card

    property string file: ""
    property real zoom: 1
    property string sheet: "" // of a workbook; empty: the first
    signal sheetPicked(string name)
    property var table: null
    property string trouble: ""
    signal zoomed(real zoom)
    signal pickAnother

    property var cell: null // being edited: { row, column, was }; row -1 is the headings
    property var asked: null // right clicked: { row, column, x, y }
    readonly property bool editing: cell !== null || asked !== null // needs the keyboard and a click elsewhere
    property string refused: "" // why the last change was not saved
    property var pending: ({}) // "row,column" of tickboxes waiting to be saved

    readonly property bool remote: file.startsWith("gsheet:")
    title: remote ? table?.name ?? "Google Sheet" : file.slice(file.lastIndexOf("/") + 1)
    note: !table ? "" : (table.more ? "first " + table.rows.length + " rows shown, the file is larger" : table.rows.length + (table.rows.length === 1 ? " row" : " rows"))
        + (table.locked ? " · " + table.locked : "") + (writer.running ? " · saving…" : "")

    property int opened: -1 // the row shown with all its text
    property real openedHeight: 0

    function zoomBy(factor) {
        const next = Math.round(Math.max(0.6, Math.min(zoom * factor, 2.5)) * 100) / 100;
        if (next !== zoom) zoomed(next);
    }

    tools: [
        IconButton { visible: card.table?.undo === true; code: 0xEB77; onClicked: { card.commit(); card.send({ op: "undo" }); } },
        IconButton { code: 0xEAF2; enabled: card.zoom > 0.6; onClicked: card.zoomBy(1 / 1.15) },
        IconButton { visible: card.width >= 380; label: Math.round(card.zoom * 100) + "%"; onClicked: card.zoomed(1) },
        IconButton { code: 0xEB0B; enabled: card.zoom < 2.5; onClicked: card.zoomBy(1.15) },
        IconButton { visible: card.remote; code: 0xEB13; enabled: !reader.running; onClicked: card.load() },
        IconButton { code: 0xEAAD; onClicked: card.pickAnother() }
    ]

    // ---- reading
    function load() {
        if (!file) return;
        if (reader.running) { again.restart(); return; }
        reader.command = ["python3", Quickshell.shellDir + "/table.py", "read", file].concat(sheet ? [sheet] : []);
        reader.asOf = writes;
        readAt = Date.now();
        reader.running = true;
    }
    onFileChanged: { table = null; trouble = ""; refused = ""; cell = null; asked = null; changes = []; pending = ({}); opened = -1; across.contentX = 0; list.contentY = 0; again.restart(); }
    onSheetChanged: { cell = null; asked = null; opened = -1; across.contentX = 0; list.contentY = 0; again.restart(); }
    Component.onCompleted: load()
    Timer { id: again; interval: 300; onTriggered: card.load() }
    FileView { path: card.remote ? "" : card.file; preload: false; watchChanges: true; printErrors: false; onFileChanged: again.restart() }
    // Nothing tells of changes made in Google, so it is asked now and then: often while the pointer is on the table,
    // and at once when it comes to one that has not been asked for a while.
    property double readAt: 0
    HoverHandler { id: pointer; parent: card; onHoveredChanged: if (hovered && card.remote && card.cell === null && !writer.running && Date.now() - card.readAt > 5000) card.load() }
    readonly property int every: pointer.hovered ? 5000 : 30000
    Timer { interval: card.every; repeat: true; running: card.remote && card.cell === null && !writer.running; onTriggered: card.load() }
    property int writes: 0
    Process {
        id: reader
        property int asOf: 0
        stdout: StdioCollector {
            onStreamFinished: {
                // Read before a change that has since been saved: it would show the old cell again.
                if (reader.asOf !== card.writes) { again.restart(); return; }
                let reply;
                try { reply = JSON.parse(text); } catch (e) { reply = { error: "The file could not be read." }; }
                card.trouble = reply.error ?? "";
                // A table that can no longer be read stays as it was, with the reason above it.
                if (!reply.error) card.show(reply);
            }
        }
    }
    function show(reply) {
        const y = list.contentY - list.originY;
        // With rows added or gone, the same number is another row.
        if (reply.rows.length !== table?.rows.length) opened = -1;
        table = reply;
        list.contentY = list.originY + Math.max(0, Math.min(y, list.contentHeight - list.height));
    }

    // ---- changing
    property var changes: [] // waiting to be written, in order
    function send(change) {
        refused = "";
        if (table?.book) change.sheet = table.sheet;
        changes = changes.concat([change]);
        write();
    }
    function write() {
        if (writer.running || !changes.length) return;
        writes++;
        writer.command = ["python3", Quickshell.shellDir + "/table.py", "edit", file];
        writer.running = true;
    }
    Process {
        id: writer
        stdinEnabled: true
        onStarted: {
            write(JSON.stringify(card.changes[0]) + "\n");
            card.changes = card.changes.slice(1);
        }
        stdout: StdioCollector {
            onStreamFinished: {
                let reply;
                try { reply = JSON.parse(text); } catch (e) { reply = { error: "The change could not be saved." }; }
                if (reply.error) { card.refused = reply.error; card.changes = []; again.restart(); }
                else { card.refused = reply.warning ?? ""; card.show(reply); }
                if (!card.changes.length) card.pending = ({});
            }
        }
        onExited: Qt.callLater(card.write)
    }

    readonly property int boxSize: size + 2
    function isTick(row, column) { return table?.ticks?.[row + "," + column] !== undefined; }
    // A formula's answer is only shown; ticking it would replace the formula.
    function canTick(row, column) { return !table.locked && !table.formulas?.[row + "," + column]; }
    function onBox(row, column, x, y) {
        const from = startOf(column) + Math.round(6 * zoom);
        return column >= 0 && isTick(row, column) && x >= from - 3 && x <= from + boxSize + 3 && y <= rowHeight;
    }
    function tick(row, column) {
        const key = row + "," + column;
        if (!canTick(row, column) || pending[key]) return;
        pending = Object.assign({ [key]: true }, pending);
        send({ op: "set", row: row, column: column, was: value(row, column), value: table.ticks[key] ? "FALSE" : "TRUE" });
    }

    function value(row, column) { return (row < 0 ? table.columns : table.rows[row])?.[column] ?? ""; }
    function edit(row, column) {
        commit();
        asked = null;
        if (!table || table.locked || column < 0 || column >= widths.length || row >= table.rows.length) return;
        // As in a spreadsheet, a formula is edited as the formula.
        cell = { row: row, column: column, was: table.formulas?.[row + "," + column] ?? value(row, column) };
        input.text = cell.was;
        reveal(row, column);
        input.forceActiveFocus();
        input.selectAll();
    }
    function commit() {
        const done = cell;
        cell = null;
        if (done && input.text !== done.was) send({ op: "set", row: done.row, column: done.column, was: done.was, value: input.text });
    }
    function leave() { commit(); asked = null; }
    // The next cell in reading order, or the one before.
    function step(by) {
        if (!cell) return;
        let column = cell.column + by, row = cell.row;
        if (column >= widths.length) { column = 0; row++; }
        if (column < 0) { column = widths.length - 1; row--; }
        if (row < -1 || row >= table.rows.length) commit();
        else edit(row, column);
    }
    function startOf(column) { return widths.slice(0, column).reduce((sum, w) => sum + w, 0); }
    function reveal(row, column) {
        const x = startOf(column), w = widths[column];
        across.contentX = Math.max(0, Math.min(Math.max(across.contentX, x + w - across.width), x));
        if (row < 0) return;
        showRows(topOf(row), rowHeight);
    }
    function topOf(row) { return row * rowHeight + (opened >= 0 && row > opened ? openedHeight - rowHeight : 0); }
    // Scrolls as little as it takes to have this stretch in view, its top first.
    function showRows(top, height) {
        const y = list.contentY - list.originY;
        list.contentY = list.originY + Math.max(0, Math.min(Math.max(y, top + height - list.height), top));
    }
    function unfold(row) {
        opened = opened === row ? -1 : row;
        if (opened >= 0) Qt.callLater(() => { if (opened >= 0) showRows(topOf(opened), openedHeight); });
    }
    function columnAt(x) {
        for (let i = 0, sum = 0; i < widths.length; i++) if (x < (sum += widths[i])) return i;
        return -1;
    }

    // ---- the table
    readonly property int size: Math.round(12 * zoom)
    FontMetrics { id: letters; font.family: Theme.font; font.pixelSize: card.size }
    readonly property real rowHeight: Math.round(size * 2)
    readonly property var widths: table ? table.chars.map(n => Math.round((Math.max(3, Math.min(n, 40)) + 1) * letters.averageCharacterWidth + 12 * zoom)) : []
    readonly property real fullWidth: widths.reduce((sum, w) => sum + w, 0)

    component CellArea: MouseArea {
        property int row: -1
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        hoverEnabled: true
        cursorShape: containsMouse && card.onBox(row, card.columnAt(mouseX), mouseX, mouseY) ? Qt.PointingHandCursor : Qt.ArrowCursor
        property int before: -1 // what was open before the first of two clicks
        onPressed: card.leave()
        onDoubleClicked: mouse => {
            const column = card.columnAt(mouse.x);
            if (mouse.button !== Qt.LeftButton || card.onBox(row, column, mouse.x, mouse.y)) return;
            // Editing, not opening: undo what the first click did.
            card.opened = before;
            card.edit(row, column);
        }
        onClicked: mouse => {
            const column = card.columnAt(mouse.x);
            if (mouse.button === Qt.LeftButton) {
                before = card.opened;
                if (card.onBox(row, column, mouse.x, mouse.y)) card.tick(row, column);
                else if (row >= 0) card.unfold(row);
                return;
            }
            if (mouse.button !== Qt.RightButton || column < 0 || card.table?.locked) return;
            const at = mapToItem(complaint.parent, mouse.x, mouse.y);
            card.asked = { row: row, column: column, x: at.x, y: at.y };
        }
    }

    component Cells: Row {
        id: cells
        property var values: []
        property bool head: false
        property int row: -1
        property bool open: false
        // Where one line of text sits in the middle of a closed row; kept when open, so it does not move.
        readonly property real pad: Math.max(0, Math.floor((card.rowHeight - letters.height) / 2))
        height: {
            let most = card.rowHeight;
            if (open) for (let i = 0; i < fields.count; i++) most = Math.max(most, fields.itemAt(i)?.implicitHeight ?? 0);
            return most;
        }
        Repeater {
            id: fields
            model: card.widths.length
            Text {
                id: entry
                required property int index
                readonly property var ticked: card.table?.ticks?.[cells.row + "," + index]
                width: card.widths[index]; height: cells.height
                leftPadding: Math.round(6 * card.zoom); rightPadding: leftPadding
                topPadding: cells.pad; bottomPadding: cells.pad
                wrapMode: cells.open ? Text.Wrap : Text.NoWrap
                maximumLineCount: cells.open ? 1000 : 1
                horizontalAlignment: card.table?.numeric[index] ? Text.AlignRight : Text.AlignLeft
                text: ticked !== undefined ? "" : cells.values[index] ?? ""
                textFormat: Text.PlainText
                elide: cells.open ? Text.ElideNone : Text.ElideRight
                font.family: Theme.font; font.pixelSize: card.size; font.bold: cells.head
                color: Theme.ink
                Rectangle {
                    visible: entry.ticked !== undefined
                    x: entry.leftPadding; y: Math.round((card.rowHeight - height) / 2)
                    width: card.boxSize; height: width; radius: Theme.round(Math.round(width / 4))
                    color: entry.ticked ? Theme.primary : "transparent"
                    border.width: entry.ticked ? 0 : 1.5
                    border.color: Theme.alpha(Theme.ink, 0.55)
                    opacity: entry.ticked === undefined ? 1 : card.pending[cells.row + "," + entry.index] ? 0.4
                        : card.canTick(cells.row, entry.index) ? 1 : 0.6
                    Glyph { anchors.centerIn: parent; visible: entry.ticked === true; code: 0xEA5E; size: Math.round(card.boxSize * 0.85); color: Theme.primaryInk }
                }
            }
        }
    }

    Label {
        id: complaint
        width: parent.width
        visible: text !== ""
        height: visible ? 22 : 0
        leftPadding: 6
        text: card.refused || card.trouble
        font.pixelSize: 11; color: Theme.error
    }
    Flickable {
        id: across
        anchors { fill: parent; topMargin: complaint.height; bottomMargin: tabs.height }
        contentWidth: Math.max(width, card.fullWidth)
        contentHeight: height
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        Column {
            width: across.contentWidth
            Rectangle {
                width: parent.width; height: card.rowHeight; radius: Theme.round(6); color: Theme.soft
                visible: card.table !== null
                Cells { head: true; values: card.table?.columns ?? [] }
                CellArea {}
            }
            ListView {
                id: list
                width: parent.width; height: across.height - card.rowHeight
                model: card.table?.rows.length ?? 0
                boundsBehavior: Flickable.StopAtBounds
                clip: true
                reuseItems: true
                delegate: Rectangle {
                    id: line
                    required property int index
                    readonly property bool open: card.opened === index
                    width: list.width; height: fields.height; radius: Theme.round(6)
                    color: open ? Theme.soft : index % 2 ? Theme.alpha(Theme.ink, 0.05) : "transparent"
                    Cells { id: fields; row: line.index; open: line.open; values: card.table?.rows[line.index] ?? [] }
                    Binding { target: card; property: "openedHeight"; value: fields.height; when: line.open; restoreMode: Binding.RestoreNone }
                    CellArea { row: line.index }
                }
            }
        }
    }
    // The sheets of a workbook.
    ListView {
        id: tabs
        anchors { left: parent.left; right: parent.right; rightMargin: 14; bottom: parent.bottom }
        visible: (card.table?.sheets?.length ?? 0) > 1
        height: visible ? 26 : 0
        orientation: ListView.Horizontal
        boundsBehavior: Flickable.StopAtBounds
        spacing: 4
        clip: true
        model: card.table?.sheets ?? []
        delegate: IconButton {
            required property string modelData
            y: 2; height: 22
            label: modelData
            prominent: card.table?.sheet === modelData
            onClicked: { card.leave(); card.sheetPicked(modelData); }
        }
    }
    // Where in the table the view is.
    Rectangle {
        visible: list.contentHeight > list.height
        anchors.right: parent.right
        width: 3; radius: Theme.round(1.5); color: Theme.alpha(Theme.ink, 0.35)
        height: Math.max(18, list.height * list.visibleArea.heightRatio)
        y: complaint.height + card.rowHeight + (list.height - height) * Math.max(0, Math.min(1, list.visibleArea.yPosition / Math.max(0.0001, 1 - list.visibleArea.heightRatio)))
    }
    Rectangle {
        visible: across.contentWidth > across.width
        anchors { bottom: parent.bottom; bottomMargin: tabs.height }
        height: 3; radius: Theme.round(1.5); color: Theme.alpha(Theme.ink, 0.35)
        width: Math.max(18, across.width * across.visibleArea.widthRatio)
        x: (across.width - width) * Math.max(0, Math.min(1, across.visibleArea.xPosition / Math.max(0.0001, 1 - across.visibleArea.widthRatio)))
    }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        function clamp(value, most) { return Math.max(0, Math.min(value, Math.max(0, most))); }
        onWheel: wheel => {
            const touch = wheel.pixelDelta.x !== 0 || wheel.pixelDelta.y !== 0;
            let dx = touch ? wheel.pixelDelta.x : wheel.angleDelta.x / 120 * card.rowHeight * 3;
            let dy = touch ? wheel.pixelDelta.y : wheel.angleDelta.y / 120 * card.rowHeight * 3;
            if (wheel.modifiers & Qt.ControlModifier) {
                if (wheel.angleDelta.y) card.zoomBy(Math.pow(1.15, wheel.angleDelta.y / 120));
                return;
            }
            if (wheel.modifiers & Qt.ShiftModifier && !dx) { dx = dy; dy = 0; }
            across.contentX = clamp(across.contentX - dx, across.contentWidth - across.width);
            list.contentY = list.originY + clamp(list.contentY - list.originY - dy, list.contentHeight - list.height);
        }
    }

    // ---- the cell being edited, over its place in the table
    Rectangle {
        visible: card.cell !== null
        x: card.cell ? card.startOf(card.cell.column) - across.contentX : 0
        y: !card.cell ? 0 : complaint.height + (card.cell.row < 0 ? 0 : card.rowHeight + card.topOf(card.cell.row) - (list.contentY - list.originY))
        width: !card.cell ? 0 : Math.max(card.widths[card.cell.column] ?? 0, Math.min(input.contentWidth + 24, across.width))
        height: card.rowHeight
        radius: Theme.round(6)
        color: Theme.surface
        border.width: 1.5
        border.color: Theme.primary
        TextInput {
            id: input
            anchors { fill: parent; leftMargin: Math.round(6 * card.zoom); rightMargin: Math.round(6 * card.zoom) }
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            selectByMouse: true
            color: Theme.ink; font.family: Theme.font; font.pixelSize: card.size
            Keys.onReturnPressed: card.commit()
            Keys.onEnterPressed: card.commit()
            Keys.onEscapePressed: card.cell = null
            Keys.onTabPressed: card.step(1)
            Keys.onBacktabPressed: card.step(-1)
        }
    }

    // ---- the right-click menu
    Rectangle {
        id: choices
        visible: card.asked !== null
        x: Math.max(0, Math.min(card.asked?.x ?? 0, parent.width - width))
        y: Math.max(0, Math.min(card.asked?.y ?? 0, parent.height - height))
        width: 180; height: rows.implicitHeight + 10
        radius: Theme.round(10)
        color: Theme.surface
        border.width: 1
        border.color: Theme.line
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
        Column {
            id: rows
            x: 5; y: 5; width: parent.width - 10
            Repeater {
                model: !card.asked ? [] : [
                    { label: "Edit cell", op: "edit" },
                    { label: "Insert row below", op: "insert-row", hidden: card.table?.book },
                    { label: "Delete row", op: "delete-row", hidden: card.table?.book || card.asked.row < 0 },
                    { label: "Insert column right", op: "insert-column", hidden: card.table?.book },
                    { label: "Delete column", op: "delete-column", hidden: card.table?.book || card.widths.length < 2 }
                ].filter(c => !c.hidden)
                Rectangle {
                    id: choice
                    required property var modelData
                    width: rows.width; height: 24; radius: Theme.round(7)
                    color: over.containsMouse ? Theme.soft : "transparent"
                    Label { x: 8; anchors.verticalCenter: parent.verticalCenter; text: choice.modelData.label; font.pixelSize: 12 }
                    MouseArea {
                        id: over
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            const at = card.asked, op = choice.modelData.op;
                            card.asked = null;
                            if (op === "edit") card.edit(at.row, at.column);
                            else card.send({ op: op, row: at.row, column: at.column });
                        }
                    }
                }
            }
        }
    }
}
