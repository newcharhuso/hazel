pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Where calendar files are kept, and the calendars followed by their address: fetched when the shell
// starts and then every "calendarRefresh" minutes (30). The addresses stay with agenda.py.
Singleton {
    id: root

    readonly property string helper: Quickshell.shellDir + "/agenda.py"
    readonly property string kept: (Quickshell.env("XDG_DATA_HOME") || Config.home + "/.local/share") + "/hazel-calendars"
    property var feeds: []     // { id, name, updated (seconds), error }
    property int revision: 0   // grows when the fetched calendars may have changed
    property string failure: "" // why the last address was not taken
    property var queue: []
    property var job: null
    readonly property bool busy: job !== null
    signal taken // an address was accepted

    function follow(address) { failure = ""; add({ args: ["subscribe", kept], input: address }); }
    function drop(id) { add({ args: ["unsubscribe", kept, id] }); }
    function refresh() { if (!queue.some(j => j.args[0] === "refresh") && job?.args[0] !== "refresh") add({ args: ["refresh", kept] }); }
    function list() { add({ args: ["feeds", kept] }); }
    function add(next) { queue.push(next); step(); }
    function step() {
        if (job !== null || queue.length === 0) return;
        job = queue.shift();
        runner.command = ["/usr/bin/python3", "-I", helper].concat(job.args);
        runner.stdinEnabled = true;
        runner.running = true;
    }

    Process {
        id: runner
        onStarted: {
            if (root.job.input !== undefined) write(root.job.input + "\n");
            stdinEnabled = false;
        }
        stdout: StdioCollector { id: answer }
        onExited: (code, status) => {
            const done = root.job;
            try {
                const found = JSON.parse(answer.text);
                if (done.args[0] === "subscribe") {
                    root.failure = found.error;
                    if (found.ok) root.taken();
                    root.list();
                } else {
                    root.feeds = found;
                }
                if (done.args[0] !== "feeds") root.revision++;
            } catch (e) {
                root.failure = "The calendar helper failed";
                console.warn("Calendars:", done.args[0], "ended with", code);
            }
            root.job = null;
            root.step();
        }
    }
    Timer {
        interval: Math.max(5, Number(Config.values.calendarRefresh) || 30) * 60000
        running: Config.loaded; repeat: true; triggeredOnStart: true
        onTriggered: { root.list(); root.refresh(); }
    }
}
