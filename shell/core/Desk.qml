pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The widgets on the desktop, added from its right-click menu and kept in Store.widgets as
// { id, kind, screen, x, y, w, h, zoom, ... }. A new kind goes into `kinds` and into DeskWindow.
Singleton {
    id: root

    readonly property var kinds: [{ kind: "table", label: "Table (CSV, Excel)", code: 0xEBA1 }]
    // Only the ids, and only a new list when they change, so that moving one does not rebuild the windows.
    property var ids: []
    readonly property string listed: Store.widgets.map(w => w.id).join("\n")
    onListedChanged: ids = listed ? listed.split("\n") : []

    function find(id) { return Store.widgets.find(w => w.id === id) ?? null; }
    function change(id, values) {
        Store.widgets = Store.widgets.map(w => w.id === id ? Object.assign({}, w, values) : w);
        Store.save();
    }
    function remove(id) {
        Store.widgets = Store.widgets.filter(w => w.id !== id);
        Store.save();
    }

    function add(kind, screen, x, y) {
        const base = { kind: kind, screen: screen, x: Math.round(x), y: Math.round(y), zoom: 1 };
        if (kind === "table") choose(file => {
            Store.widgets = Store.widgets.concat([Object.assign(base, { id: Date.now().toString(36), file: file, w: 560, h: 340 })]);
            Store.save();
        });
    }

    // Asks for a table's file; nothing happens if none is chosen.
    property var chosen: null
    function choose(then) {
        if (picker.running) return;
        chosen = then;
        picker.running = true;
    }
    Process {
        id: picker
        command: ["python3", Quickshell.shellDir + "/table.py", "pick"]
        stdout: StdioCollector {
            onStreamFinished: {
                let reply;
                try { reply = JSON.parse(text); } catch (e) { reply = { error: "The file picker did not answer." }; }
                if (reply.error) Quickshell.execDetached(["notify-send", "-a", "Hazel", "No table added", reply.error]);
                else if (reply.file) root.chosen?.(reply.file);
                root.chosen = null;
            }
        }
    }
}
