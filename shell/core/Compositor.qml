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
    Component.onCompleted: { blur(); dress(); }

    // "windowTheme": the windows' borders, corners, shadow and gaps follow the theme. They are written as Lua to
    // the state folder, which hypr/hazel-shell.lua loads after the user's own settings, so they last over a reload
    // or a restart of Hyprland; the user's config is not changed. In every theme the windows' top and bottom line up
    // with the sidebar's cards (`edge`, as in Bar). NieR and Phantom are square and stand further apart: NieR's
    // windows throw its soft dark shadow, Phantom's a hard red one; the others keep the user's own look.
    readonly property int edge: 10 // how far Bar's cards stand from the screen's top and bottom
    readonly property string look: Config.values.windowTheme !== true ? "" : Theme.phantom ? "phantom" : Theme.nier ? "nier" : "plain"
    readonly property string windowFile: {
        const head = "-- Written by the Hazel sidebar (core/Compositor) and loaded by hypr/hazel-shell.lua.\n";
        if (look === "") return head + "-- \"Windows follow the theme\" is off.";
        const rgb = role => /^#[0-9a-fA-F]{6}$/.test(Theme.colors[role] ?? "") ? `"rgb(${Theme.colors[role].slice(1)})"` : "nil";
        const primary = rgb("mPrimary"), secondary = rgb("mSecondary"), surface = rgb("mSurface"), ink = rgb("mOnSurface");
        const onSecondary = rgb("mOnSecondary"), error = rgb("mError"), onError = rgb("mOnError");
        const borders = `hl.config({ general = { col = { active_border = ${primary}, inactive_border = ${surface} } }, group = {\n`
            + `    col = { border_active = ${secondary}, border_inactive = ${surface}, border_locked_active = ${error}, border_locked_inactive = ${surface} },\n`
            + `    groupbar = { col = { active = ${secondary}, inactive = ${surface}, locked_active = ${error}, locked_inactive = ${surface} },\n`
            + `        text_color = ${onSecondary}, text_color_inactive = ${ink}, text_color_locked_active = ${onError}, text_color_locked_inactive = ${ink} } } })\n`;
        // the user's own look: only the top and bottom gaps are ours
        if (look === "plain") return head + borders + 'local own = hl.get_config("general.gaps_out")\n'
            + `hl.config({ general = { gaps_out = { top = ${edge}, right = own.right, bottom = ${edge}, left = own.left } } })`;
        const shadow = look === "phantom" ? "offset = { 5, 5 }, range = 1, render_power = 1, color = 0xffe60012" // 6 px each way, as the cards' shadows
            : "offset = { 4, 4 }, range = 1, render_power = 1, color = 0x38000000";
        return head + borders + `hl.config({ general = { gaps_in = 8, gaps_out = { top = ${edge}, right = 18, bottom = ${edge}, left = 18 } },\n`
            + `    decoration = { rounding = 0, shadow = { enabled = true, sharp = true, ${shadow} } } })`;
    }
    onWindowFileChanged: dress()
    // Writes the file and applies it. A look that keeps some of the user's own values needs their config read again
    // first, which only a reload does; the reload brings us back here through "configreloaded".
    property bool redress: false
    function dress() {
        if (dresser.running) { redress = true; return; }
        dresser.command = ["sh", "-c", 'f=$1; if [ "$(cat "$f" 2>/dev/null)" != "$2" ]; then '
            + '[ -z "$3" ] && [ ! -e "$f" ] && exit 0; mkdir -p "${f%/*}" && printf "%s\\n" "$2" >"$f.new" && mv "$f.new" "$f" || exit 1; '
            + 'case $3 in ""|plain) exec hyprctl reload ;; esac; fi; '
            + 'if [ -n "$3" ]; then out=$(hyprctl eval "dofile([[$f]])") && [ "$out" = ok ] || { echo "$out" >&2; exit 1; }; fi',
            "sh", Config.stateDir + "/hyprland.lua", windowFile, look];
        dresser.running = true;
    }
    Process {
        id: dresser
        stderr: StdioCollector { onStreamFinished: if (text.trim()) console.warn("Window look:", text.trim()) }
        onExited: if (root.redress) { root.redress = false; Qt.callLater(root.dress); }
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
                root.dress(); // for a config without Hazel's line in it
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
