pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Windows, tiling and workspaces from Hyprland.
Singleton {
    id: root

    property var clients: []
    property var monitors: []
    property var workspaces: []
    property var rules: []
    property string active: ""

    // A monitor is compact while its shown workspace has a tiled window; a special workspace doesn't count.
    function tiled(name) {
        const m = monitors.find(m => m.name === name);
        if (!m) return false;
        return clients.some(c => c.mapped && !c.hidden && !c.floating && c.monitor === m.id
            && c.workspace.name === m.activeWorkspace.name);
    }
    // Workspaces a monitor shows: those a rule assigns to it, plus any living on it now.
    function spaces(name) {
        const ids = new Set();
        for (const r of rules) {
            const id = Number(r.workspaceString);
            if (id > 0 && r.monitor === name) ids.add(id);
        }
        for (const w of workspaces) {
            if (w.id > 0) w.monitor === name ? ids.add(w.id) : ids.delete(w.id);
        }
        const m = monitors.find(m => m.name === name);
        return [...ids].sort((a, b) => a - b).map(id => ({
            id: id,
            used: clients.some(c => c.mapped && c.workspace.id === id),
            active: m?.activeWorkspace.id === id
        }));
    }
    function focusWorkspace(id) { Quickshell.execDetached(["hyprctl", "dispatch", `hl.dsp.focus({ workspace = ${id} })`]); }
    function focusWindow(address) { Quickshell.execDetached(["hyprctl", "dispatch", `hl.dsp.focus({ window = "address:${address}" })`]); }
    // For one window by its address; one that is gone is left alone.
    function onWindow(call) { Quickshell.execDetached(["hyprctl", "dispatch", call]); again.restart(); }
    function closeWindow(address) { onWindow(`hl.dsp.window.close({ window = "address:${address}" })`); }
    function toggleFloating(address) { onWindow(`hl.dsp.window.float({ action = "toggle", window = "address:${address}" })`); }
    function bringWindow(address, monitor) {
        const shown = monitors.find(m => m.name === monitor)?.activeWorkspace;
        if (!shown) return;
        const to = shown.id > 0 ? shown.id : JSON.stringify("name:" + shown.name);
        onWindow(`hl.dsp.window.move({ workspace = ${to}, follow = true, window = "address:${address}" })`);
    }
    function refresh() { if (query.running) again.restart(); else query.running = true; }

    // Blur behind the translucent cards. The shell registers the rule itself, so it needs no line in the
    // user's config; a reload of that config drops runtime rules, so it is registered again then.
    function blur() {
        Quickshell.execDetached(["hyprctl", "eval",
            'hl.layer_rule({ name = "hazel-blur", match = { namespace = "^hazel-shell$" }, blur = true, ignore_alpha = 0.2 })']);
    }
    Component.onCompleted: blur()

    // "windowTheme": the windows' corners, shadow and gaps follow the theme. In every theme their top and bottom line
    // up with the sidebar's cards (`edge`, as in Bar). NieR and Phantom are square and stand further apart: NieR's
    // windows throw its soft dark shadow, Phantom's a hard red one; the others keep the user's own look. The user's own values are read from Hyprland before the
    // first change, kept in the state file (the shell may restart meanwhile), and put back for the other themes or
    // when the switch goes off. A reload of the user's config brings back their values: they are read again then.
    readonly property string windowLook: Config.values.windowTheme !== true ? ""
        : Theme.file.dark === undefined ? "wait" // the palette is not read yet
        : Theme.phantom ? "phantom" : Theme.nier ? "nier" : "plain"
    readonly property int edge: 10 // how far Bar's cards stand from the screen's top and bottom
    onWindowLookChanged: dress()
    Connections { target: Store; function onReadyChanged() { root.dress(); } }
    function dress() {
        if (!Store.ready || windowLook === "wait" || own.running) return;
        if (windowLook === "") {
            if (Store.windowsOwn) { setWindows(Store.windowsOwn); Store.windowsOwn = null; Store.save(); }
        } else if (Store.windowsOwn?.gapsIn) setWindows(look(windowLook));
        else own.running = true; // then dresses them (kept from before gaps were part of it: only the gaps are read)
    }
    function look(kind) {
        const own = Store.windowsOwn;
        if (kind === "plain") return Object.assign({}, own, { gapsOut: [edge, own.gapsOut[1], edge, own.gapsOut[3]] });
        const gaps = { gapsIn: [8, 8, 8, 8], gapsOut: [edge, 18, edge, 18] };
        return Object.assign(kind === "phantom" ? { rounding: 0, enabled: true, sharp: true, offset: [5, 5], range: 1, power: 1, color: "ffe60012" } // 6 px each way, as the cards' shadows
            : { rounding: 0, enabled: true, sharp: true, offset: [4, 4], range: 1, power: 1, color: "38000000" }, gaps);
    }
    function setWindows(v) {
        const side = g => `{ top = ${Math.round(g[0])}, right = ${Math.round(g[1])}, bottom = ${Math.round(g[2])}, left = ${Math.round(g[3])} }`;
        const gaps = v.gapsIn?.length === 4 && v.gapsOut?.length === 4 ? `general = { gaps_in = ${side(v.gapsIn)}, gaps_out = ${side(v.gapsOut)} }, ` : "";
        Quickshell.execDetached(["hyprctl", "eval", `hl.config({ ${gaps}decoration = { rounding = ${Math.round(v.rounding)}, shadow = { enabled = ${!!v.enabled}, `
            + `sharp = ${!!v.sharp}, offset = { ${Math.round(v.offset[0])}, ${Math.round(v.offset[1])} }, range = ${Math.round(v.range)}, `
            + `render_power = ${Math.round(v.power)}, color = 0x${/^[0-9a-fA-F]{8}$/.test(v.color) ? v.color : "ee1a1a1a"} } } })`]);
    }
    // Reads the user's own corners and shadow, the options separated by a record separator.
    Process {
        id: own
        command: ["sh", "-c", "for o in rounding shadow:enabled shadow:sharp shadow:offset shadow:range shadow:render_power shadow:color; do hyprctl -j getoption decoration:$o; printf '\\036'; done; for o in gaps_in gaps_out; do hyprctl -j getoption general:$o; printf '\\036'; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const p = text.split("\u001e").filter(s => s.trim()).map(s => JSON.parse(s));
                    if (p.length !== 9) throw new Error("expected nine options");
                    const gap = o => String(o.css ?? "").trim().split(/\s+/).map(Number);
                    const read = { rounding: p[0].int, enabled: p[1].bool, sharp: p[2].bool, offset: p[3].vec2, range: p[4].int,
                        power: p[5].int, color: String(p[6].gradient ?? "").split(" ")[0], gapsIn: gap(p[7]), gapsOut: gap(p[8]) };
                    if (read.gapsIn.length !== 4 || read.gapsOut.length !== 4 || read.gapsIn.concat(read.gapsOut).some(isNaN)) throw new Error("gaps unreadable");
                    // Saved before gaps were part of the look: the rest on screen is the theme's, so only the gaps are new.
                    const kept = Store.windowsOwn;
                    Store.windowsOwn = kept ? Object.assign({}, kept, { gapsIn: read.gapsIn, gapsOut: read.gapsOut }) : read;
                    Store.save();
                    Qt.callLater(root.dress);
                } catch (e) { console.warn("Window look:", e); }
            }
        }
    }

    Process {
        id: query
        running: true
        command: ["sh", "-c", "hyprctl -j clients; printf '\\036'; hyprctl -j monitors; printf '\\036'; hyprctl -j workspaces; printf '\\036'; hyprctl -j workspacerules"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.split("\u001e");
                try {
                    root.clients = JSON.parse(parts[0]);
                    root.monitors = JSON.parse(parts[1]);
                    root.workspaces = JSON.parse(parts[2]);
                    root.rules = JSON.parse(parts[3]);
                    root.active = root.clients.find(c => c.focusHistoryID === 0)?.address ?? "";
                } catch (e) { console.warn("Hyprland:", e); }
            }
        }
    }
    Timer { id: again; interval: 60; onTriggered: root.refresh() }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "configreloaded") {
                root.blur();
                // The user's values are back: read them again and dress the windows once more.
                if (Store.windowsOwn && root.windowLook !== "" && root.windowLook !== "wait") { Store.windowsOwn = null; root.dress(); }
            }
            // Only the address of a newly focused window matters: "activewindow" repeats on every title change.
            if (event.name === "activewindow" || (event.name === "activewindowv2" && "0x" + event.data === root.active)) return;
            if (/^(openwindow|closewindow|movewindow|workspace|focusedmon|changefloating|activespecial|activewindowv2|monitor|fullscreen|createworkspace|destroyworkspace|moveworkspace|pin)/.test(event.name))
                again.restart();
        }
    }
    // For changes no event announces.
    Timer { interval: 30000; running: true; repeat: true; onTriggered: root.refresh() }
}
