pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Steam's and Heroic's downloads, in the shape the download list wants (see Downloads, which merges them in). Read
// from the files the two keep (games.py); where one has its debug port open, it is also asked and told things
// through that (steam.py, heroic.py).
Singleton {
    id: root

    readonly property bool enabled: Config.values.gameDownloads !== false
    property var active: [] // like the engine's, plus { game: "Steam" | "Heroic", unknown: no progress is known }
    readonly property var finished: Store.gameDone
    property var unseen: [] // finished since the list was last opened
    readonly property real speed: active.reduce((sum, i) => sum + (i.status === "active" ? i.speed : 0), 0)

    property var before: ({}) // the active ones of the last reading, by id
    property var points: ({}) // id to [[time, bytes]] of the last 20 seconds, for the speed
    property bool first: true // the first reading only sets the baseline
    // Steam's live view and controls (steam.py), only when its debug port is on; {} until it answers.
    property var live: ({})
    readonly property bool canControl: live.ok === true
    property int refused: 0 // readings in a row where Steam's port did not answer
    // Closed port: the download list says so once, while a Steam download is on, until it is dismissed for good.
    readonly property bool hint: !canControl && !Store.steamPortTold && refused >= 3 && active.some(i => i.game === "Steam")
    function hintDone() { Store.steamPortTold = true; Store.save(); }
    // Heroic's queue as it tells it itself, when its debug port is on; {} until it answers.
    property var heroicLive: ({})

    function consume(reply) {
        const now = Date.now(), items = [], current = {};
        const add = (id, name, game, state, done, total, measured, extra) => {
            const seen = (points[id] ?? []).filter(p => now - p[0] < 20000);
            if (measured !== null) seen.push([now, measured]);
            points[id] = seen;
            let speed = 0;
            if (state === "downloading" && seen.length > 1) speed = Math.max(0, (seen[seen.length - 1][1] - seen[0][1]) / ((seen[seen.length - 1][0] - seen[0][0]) / 1000));
            const left = speed > 0 && total > done ? (total - done) / speed : 0;
            // Heroic's progress is not known from here; it comes in through `exact`.
            const item = Object.assign({ gid: id, name: name, game: game, done: done, total: total, unknown: game !== "Steam" || total <= 0, speed: speed, upSpeed: 0, eta: left,
                torrent: false, status: state === "downloading" ? "active" : state === "paused" ? "paused" : "waiting" }, extra);
            if (item.exact) {
                if (item.exact.speed > 0) { item.speed = item.exact.speed; item.eta = item.exact.eta; }
                if (item.exact.total > 0) { item.done = item.exact.done; item.total = item.exact.total; item.phase = item.exact.phase; item.unknown = false; }
            }
            items.push(item);
            current[id] = item;
        };
        for (const g of reply.steam ?? []) {
            if (!["downloading", "queued", "paused"].includes(g.state)) continue;
            // What Steam itself says wins: it knows of a pause at once, its file only after a while.
            const mine = (live.items ?? []).find(i => String(i.appid) === g.id.slice(6));
            const state = mine && !mine.completed ? (mine.paused ? "paused" : mine.active ? "downloading" : "queued") : g.state;
            const own = live.overview && String(live.overview.appid) === g.id.slice(6) && state === "downloading";
            add(g.id, g.name, "Steam", state, g.done, g.total, g.done,
                { phase: g.installing ? "Installing" : "", path: g.path, control: canControl && !!mine, appid: g.id.slice(6),
                  exact: own ? exactly(live.overview) : null });
        }
        const heroics = reply.heroic ?? [];
        for (const h of heroics) {
            // What Heroic itself says wins, where it can be asked.
            const app = h.id.slice(7), at = heroicLive.ok ? heroicLive.queue.indexOf(app) : -1;
            const state = at < 0 ? h.state : at > 0 || heroicLive.state === "idle" ? "queued" : heroicLive.state === "paused" ? "paused" : "downloading";
            add(h.id, h.name, "Heroic", state, 0, h.total, null, { phase: h.kind === "update" ? "Update" : "", path: h.path, appid: app,
                control: at >= 0,
                canMove: at > (heroicLive.state === "running" ? 1 : 0), // never past the one being downloaded
                exact: h.progress ? Object.assign({ phase: h.kind === "update" ? "Update" : "" }, h.progress) : null });
        }
        if (heroics.length === 0) heroicLive = ({});
        else if (!porter.running) porter.running = true;

        // Gone from the queue and now installed or marked done: finished. Gone otherwise: cancelled, so no word of it.
        if (!first) {
            const ended = [];
            for (const id in before) {
                if (current[id]) continue;
                const steam = (reply.steam ?? []).find(g => g.id === id && g.state === "installed");
                // Heroic keeps older results too: only one that has just ended is this download's.
                const heroic = (reply.heroicDone ?? []).find(h => h.id === id && now - h.ended < 120000);
                if (steam) ended.push({ gid: id, name: steam.name, game: "Steam", size: steam.size || steam.total, path: steam.path });
                else if (heroic) ended.push({ gid: id, name: heroic.name, game: "Heroic", size: heroic.size, path: heroic.path });
            }
            if (ended.length) {
                const time = Math.floor(now / 1000);
                Store.gameDone = ended.map(e => Object.assign(e, { time: time })).concat(Store.gameDone.filter(d => !ended.some(e => e.gid === d.gid))).slice(0, 20);
                Store.save();
                unseen = unseen.concat(ended.map(e => ({ name: e.name })));
            }
        }
        for (const id in points) if (!current[id]) delete points[id];
        before = current;
        first = false;
        const rank = { active: 0, waiting: 1, paused: 2 };
        active = items.sort((a, b) => rank[a.status] - rank[b.status] || a.name.localeCompare(b.name));
    }

    // Steam's own byte counts: the fetching stage first, then putting the files in place.
    function exactly(o) {
        const fetching = o.fetch && o.fetch.bytes_total > 0 && o.fetch.bytes_in_progress < o.fetch.bytes_total;
        const part = fetching ? o.fetch : o.stage;
        return { speed: o.speed, eta: o.eta, done: part?.bytes_in_progress ?? 0, total: part?.bytes_total ?? 0, phase: fetching ? "" : "Installing" };
    }
    function dismiss(gid) { Store.gameDone = Store.gameDone.filter(d => d.gid !== gid); Store.save(); }
    function clear() { Store.gameDone = []; Store.save(); }
    // Later, not now: it is asked from within the very change that announced the news.
    function markSeen() { Qt.callLater(() => { if (unseen.length) unseen = []; }); }
    function owns(gid) { return /^(steam|heroic):/.test(String(gid)); }
    function show(item) { if (item.game === "Steam") Quickshell.execDetached(["xdg-open", "steam://nav/downloads"]); }
    // pause, resume, up, down (Steam) or remove (Heroic), through the program's debug port; then look again at once.
    function steer(item, op) {
        if (item.control !== true) return;
        steerer.command = ["python3", Quickshell.shellDir + (item.game === "Steam" ? "/steam.py" : "/heroic.py"), "do", op, item.appid];
        steerer.running = true;
    }

    Process {
        id: reader
        command: ["python3", Quickshell.shellDir + "/games.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                let reply;
                try { reply = JSON.parse(text); } catch (e) { return; }
                root.consume(reply);
            }
        }
    }
    Process {
        id: viewer
        command: ["python3", Quickshell.shellDir + "/steam.py", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                let reply;
                try { reply = JSON.parse(text); } catch (e) { reply = {}; }
                root.live = reply;
                root.refused = reply.ok === true ? 0 : root.refused + 1; // open: exact progress and controls, noticed whenever it happens
                if (!reader.running) reader.running = true; // show the change at once
            }
        }
    }
    Process {
        id: porter
        command: ["python3", Quickshell.shellDir + "/heroic.py", "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                let reply;
                try { reply = JSON.parse(text); } catch (e) { reply = {}; }
                const changed = JSON.stringify(reply) !== JSON.stringify(root.heroicLive);
                root.heroicLive = reply;
                if (changed && !reader.running) reader.running = true;
            }
        }
    }
    Process {
        id: steerer
        onRunningChanged: if (!running && !viewer.running) viewer.running = true
    }
    // Often while something downloads, and now and then to notice a start.
    Timer {
        interval: root.active.length > 0 ? 3000 : 12000
        running: root.enabled
        repeat: true
        triggeredOnStart: true
        onTriggered: { if (!viewer.running) viewer.running = true; else if (!reader.running) reader.running = true; }
    }
    onEnabledChanged: if (!enabled) { active = []; before = ({}); points = ({}); first = true; unseen = []; heroicLive = ({}); }
}
