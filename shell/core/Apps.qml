pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray

// The dock: pinned and running programs. A program's tray item is also carried by its dock entry (for its menu and to
// bring the program back), and is also listed with the other tray items ("trayOfDocked").
Singleton {
    id: root

    function plain(s) { return String(s ?? "").replace(/_status_icon.*$/, "").toLowerCase().replace(/[^a-z0-9]/g, ""); }
    function same(a, b) { return a.length >= 4 && b.length >= 4 && (a.includes(b) || b.includes(a)); }
    // An icon is a theme's name or, as game launchers write it, the path of a picture.
    function picture(name, fallback) {
        if (String(name).startsWith("/")) return "file://" + name;
        return fallback ? Quickshell.iconPath(name, fallback) : Quickshell.iconPath(name, true);
    }
    // Shortcuts on the desktop are not among the installed applications, so they are read apart (desktop.py), and
    // again whenever the launcher opens.
    property var shortcuts: []
    function refresh() { reading.running = true; }
    Component.onCompleted: refresh()
    Process {
        id: reading
        command: ["python3", Quickshell.shellDir + "/desktop.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.shortcuts = JSON.parse(text).map(s => Object.assign(s, {
                        actions: [],
                        execute: () => Quickshell.execDetached(["sh", "-c",
                            'gio launch "$0" || notify-send -u critical -a Hazel "Could not start $1"', s.file, s.name])
                    }));
                } catch (e) { console.warn("Desktop shortcuts:", e); }
            }
        }
    }
    // An application by its id or window class, installed ones first.
    function lookup(name) {
        const key = String(name ?? "").toLowerCase();
        return DesktopEntries.heuristicLookup(name)
            ?? shortcuts.find(s => s.id.toLowerCase() === key || s.startupClass.toLowerCase() === key) ?? null;
    }
    // Everything there is to start. A shortcut to what is listed already, by file name, name or command, is left out.
    readonly property var everything: {
        const list = [...DesktopEntries.applications.values].filter(e => !e.noDisplay);
        const taken = new Set();
        const marks = e => ["id " + e.id.toLowerCase(), "name " + e.name.toLowerCase(), "exec " + e.execString];
        for (const e of list) marks(e).forEach(m => taken.add(m));
        for (const s of shortcuts) {
            if (marks(s).some(m => taken.has(m))) continue;
            marks(s).forEach(m => taken.add(m));
            list.push(s);
        }
        return list;
    }

    function icon(name) {
        const entry = lookup(name);
        return picture(entry?.icon ?? name, "application-x-executable");
    }

    // Pinned are the config's programs, plus those pinned from the dock, less those unpinned there.
    readonly property var pins: Config.pinned.filter(p => !Store.undocked.includes(p.class.toLowerCase())).concat(Store.docked)
    function pinned(cls) { return pins.some(p => p.class.toLowerCase() === cls.toLowerCase()); }
    function pin(cls, id, on) {
        const key = cls.toLowerCase(), configured = Config.pinned.some(p => p.class.toLowerCase() === key);
        const added = Store.docked.filter(p => p.class.toLowerCase() !== key), removed = Store.undocked.filter(c => c !== key);
        if (on && !configured) added.push({ id: id, class: cls });
        if (!on && configured) removed.push(key);
        Store.docked = added;
        Store.undocked = removed;
        Store.save();
    }

    // The dock's pin for an application, however its id or window class was written.
    function pinOf(entry) {
        if (!entry) return null;
        const names = [entry.id, entry.startupClass].filter(n => n).map(n => n.toLowerCase());
        return pins.find(p => names.includes(p.class.toLowerCase()) || names.includes(p.id.toLowerCase())
            || lookup(p.id)?.id === entry.id) ?? null;
    }
    function toggleEntry(entry) {
        const found = pinOf(entry);
        if (found) pin(found.class, found.id, false);
        else pin(entry.startupClass || entry.id, entry.id, true);
    }

    readonly property var model: {
        const apps = [], byClass = {};
        for (const p of pins) {
            const app = { id: p.id, cls: p.class, windows: [], tray: null, active: false };
            apps.push(app);
            byClass[p.class.toLowerCase()] = app;
        }
        for (const c of Compositor.clients) {
            if (!c.mapped || !c.class) continue;
            const key = c.class.toLowerCase();
            let app = byClass[key];
            if (!app) {
                // A pin made from the application list may not know the class its windows use.
                const id = lookup(c.class)?.id;
                app = id ? apps.find(a => a.id === id) : undefined;
                if (app) { byClass[key] = app; app.cls = c.class; }
            }
            if (!app) {
                app = { id: c.class, cls: c.class, windows: [], tray: null, active: false };
                byClass[key] = app;
                apps.push(app);
            }
            app.windows.push(c.address);
            if (c.address === Compositor.active) app.active = true;
        }
        const rest = [];
        for (const item of SystemTray.items.values) {
            const found = apps.find(a => !a.tray && [plain(a.id), plain(a.cls)].some(mine =>
                [plain(item.id), plain(item.title)].some(theirs => same(mine, theirs))));
            if (found) found.tray = item;
            // Listed with the others too, unless asked not to: a program in the dock is easier found there.
            if (!found || Config.values.trayOfDocked !== false) rest.push(item);
        }
        return { apps: apps, tray: rest };
    }

    // Every start is counted, wherever it was asked from: the launcher can order by it.
    function count(entry) {
        Store.launches = Object.assign({}, Store.launches, { [entry.id]: (Store.launches[entry.id] ?? 0) + 1 });
        Store.save();
    }
    function start(entry) {
        if (!entry) return;
        count(entry);
        entry.execute();
    }

    function launch(app) {
        if (app.windows.length === 0) {
            if (app.tray && !app.tray.onlyMenu) app.tray.activate();
            else start(lookup(app.id));
            return;
        }
        // Repeated clicks cycle through an app's windows.
        const next = app.active && app.windows.length > 1 ? app.windows[app.windows.length - 1] : app.windows[0];
        Compositor.focusWindow(next);
    }
}
