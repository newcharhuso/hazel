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
            if (event.name === "configreloaded") root.blur();
            // Only the address of a newly focused window matters: "activewindow" repeats on every title change.
            if (event.name === "activewindow" || (event.name === "activewindowv2" && "0x" + event.data === root.active)) return;
            if (/^(openwindow|closewindow|movewindow|workspace|focusedmon|changefloating|activespecial|activewindowv2|monitor|fullscreen|createworkspace|destroyworkspace|moveworkspace|pin)/.test(event.name))
                again.restart();
        }
    }
    // For changes no event announces.
    Timer { interval: 30000; running: true; repeat: true; onTriggered: root.refresh() }
}
