pragma Singleton
import QtQuick
import Quickshell

// Which cards the sidebar shows and in what order: "layout" in the settings or config,
// { "top": [...], "middle": [...], "bottom": [...], "hidden": [...], "priority": [...], "slim": [...] }.
// Cards left out of it keep their usual place. Cards can change between top and bottom; the middle ones show as
// room allows. When the screen is too short, cards go slim to make room, those not in "priority" first; the ones in
// "slim" are always slim.
Singleton {
    id: root

    readonly property var titles: ({
        clock: "Clock and date", dock: "Dock", spaces: "Workspaces", notify: "Notifications button", media: "Media player",
        calendar: "Month calendar", weather: "Weather", load: "System load",
        tray: "Tray and privacy", toggles: "Quick switches", plugins: "Downloads, phone, displays, power",
        controls: "Network, sound and session"
    })
    readonly property var standard: ({
        top: ["clock", "dock", "spaces", "notify", "media"],
        middle: ["calendar", "weather", "load"],
        bottom: ["tray", "toggles", "plugins", "controls"]
    })

    function read(saved) {
        const out = { top: [], middle: [], bottom: [], hidden: [], priority: [], slim: [] }, seen = new Set();
        const list = v => Array.isArray(v) ? v : [];
        for (const group of ["top", "middle", "bottom"]) {
            for (const name of list(saved?.[group])) {
                // a middle card stays in the middle, the others outside it
                const fits = titles[name] !== undefined && standard.middle.includes(name) === (group === "middle");
                if (fits && !seen.has(name)) { out[group].push(name); seen.add(name); }
            }
        }
        for (const group of ["top", "middle", "bottom"])
            for (const name of standard[group]) if (!seen.has(name)) out[group].push(name);
        // the last card holds the way to the settings, so it cannot be hidden
        out.hidden = list(saved?.hidden).filter(n => titles[n] !== undefined && n !== "controls");
        out.priority = list(saved?.priority).filter(n => titles[n] !== undefined);
        out.slim = list(saved?.slim).filter(n => titles[n] !== undefined);
        return out;
    }
    readonly property string key: JSON.stringify(read(Config.values.layout))
    readonly property var now: JSON.parse(key)
    function hidden(name) { return now.hidden.includes(name); }
    function priority(name) { return now.priority.includes(name); }
    function forcedSlim(name) { return now.slim.includes(name); }
    // The order in which cards give up room when the screen is short: the ones that matter least go first.
    readonly property var slimOrder: ["load", "calendar", "media", "plugins", "weather", "notify", "tray", "toggles", "dock", "clock", "spaces", "controls"]

    function change(edit) {
        const next = JSON.parse(key);
        edit(next);
        Config.set("layout", next);
    }
    function move(group, name, way) {
        change(next => {
            const list = next[group], at = list.indexOf(name), to = at + way;
            if (at < 0 || to < 0 || to >= list.length) return;
            list.splice(at, 1);
            list.splice(to, 0, name);
        });
    }
    // From top to bottom or back, arriving at the end nearer the middle.
    function cross(group, name) {
        change(next => {
            next[group].splice(next[group].indexOf(name), 1);
            if (group === "top") next.bottom.unshift(name);
            else next.top.push(name);
        });
    }
    function toggle(name) {
        change(next => {
            if (next.hidden.includes(name)) next.hidden = next.hidden.filter(n => n !== name);
            else next.hidden.push(name);
        });
    }
    function togglePriority(name) {
        change(next => {
            if (next.priority.includes(name)) next.priority = next.priority.filter(n => n !== name);
            else next.priority.push(name);
        });
    }
    function toggleSlim(name) {
        change(next => {
            if (next.slim.includes(name)) next.slim = next.slim.filter(n => n !== name);
            else next.slim.push(name);
        });
    }
}
