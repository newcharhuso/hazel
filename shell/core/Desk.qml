pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The widgets on the desktop, added from its right-click menu and kept in Store.widgets as
// { id, kind, screen, x, y, w, h, zoom, file }. A new kind goes into `kinds` and into DeskWindow.
Singleton {
    id: root

    readonly property var kinds: [{ kind: "table", label: "Table (CSV, Excel)", code: 0xEBA1 }, { kind: "note", label: "Sticky note", code: 0xEB6D }, { kind: "phone", label: "Phone (KDE Connect)", code: 0xEA8A }, { kind: "gsheet", label: "Google Sheet", code: 0xEA76 }]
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

    property string fresh: "" // a note just added, to be written on at once
    function put(widget) {
        Store.widgets = Store.widgets.concat([widget]);
        Store.save();
    }
    function add(kind, screen, x, y) {
        const base = { id: Date.now().toString(36), kind: kind, screen: screen, x: Math.round(x), y: Math.round(y), zoom: 1 };
        if (kind === "table") choose("table", file => put(Object.assign(base, { file: file, w: 560, h: 340 })));
        if (kind === "phone") put(Object.assign(base, { w: 380, h: 460 }));
        // Chosen on the widget itself, which then becomes a table.
        if (kind === "gsheet") put(Object.assign(base, { file: "", w: 360, h: 320 }));
        if (kind === "note" && !creator.running) {
            // A new, empty Markdown file; never over one that is there.
            const file = notes + "/Note " + Qt.formatDateTime(new Date(), "yyyy-MM-dd HH.mm.ss") + ".md";
            creator.widget = Object.assign(base, { file: file, w: 260, h: 240 });
            creator.command = ["sh", "-c", 'mkdir -p -- "$1" && set -C && : > "$2"', "sh", notes, file];
            creator.running = true;
        }
    }
    // Where new notes go: "notesDir" in the config.
    readonly property string notes: Config.path(Config.values.notesDir ?? "~/Documents/Notes")
    Process {
        id: creator
        property var widget: null
        onExited: code => {
            if (code !== 0) { Quickshell.execDetached(["notify-send", "-a", "Hazel", "No note added", "A file could not be made in " + root.notes]); return; }
            root.fresh = widget.id;
            root.put(widget);
        }
    }

    // Asks for a table's, a note's or a key's file; nothing happens if none is chosen.
    property var chosen: null
    function choose(kind, then) {
        if (picker.running) return;
        chosen = then;
        picker.command = ["python3", Quickshell.shellDir + "/table.py", "pick"].concat(kind === "note" ? ["md"] : kind === "key" ? ["json"] : []);
        picker.running = true;
    }
    Process {
        id: picker
        stdout: StdioCollector {
            onStreamFinished: {
                let reply;
                try { reply = JSON.parse(text); } catch (e) { reply = { error: "The file picker did not answer." }; }
                if (reply.error) Quickshell.execDetached(["notify-send", "-a", "Hazel", "No file chosen", reply.error]);
                else if (reply.file) root.chosen?.(reply.file);
                root.chosen = null;
            }
        }
    }
}
