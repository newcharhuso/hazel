pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../ConfigFile.js" as ConfigFile

// The Download Manager's engine, downloadsd, through its published API (see its INTEGRATION.md): we read the
// snapshot it writes, send it commands with downloads-ctl and edit its config file. All the UI is ours.
Singleton {
    id: root

    property var snap: null
    property bool present: false // downloads-ctl is installed
    readonly property bool installed: present || snap !== null
    // Something worth showing the icon for even without the engine: Steam's or Heroic's downloads.
    readonly property bool anything: installed || Games.active.length + Games.unseen.length > 0
    property double clock: Date.now()
    readonly property bool engine: snap !== null && clock - snap.updatedMs < 6000
    readonly property bool online: engine && snap.online
    readonly property var pending: engine ? snap.pending : []
    // Steam's and Heroic's downloads are listed like the engine's (see Games).
    readonly property var active: (engine ? snap.active : []).concat(Games.active)
    readonly property var failed: engine ? snap.failed : []
    readonly property var finished: (snap?.finished ?? []).concat(Games.finished).sort((a, b) => (b.time ?? 0) - (a.time ?? 0))
    readonly property var unseen: (snap?.unseen ?? []).concat(Games.unseen)
    readonly property real speed: (engine && snap.totalSpeed > 0 ? snap.totalSpeed : 0) + Games.speed
    readonly property var settings: snap?.settings ?? ({})
    readonly property var ui: settings.ui ?? ({})
    property string error: "" // the last command's refusal, for the open menu to show
    property double asked: -1 // the last promptRequest seen
    signal promptWanted

    function bytes(n) {
        n = Number(n) || 0;
        if (n >= 1073741824) return (n / 1073741824).toFixed(1) + " GB";
        if (n >= 1048576) return (n / 1048576).toFixed(1) + " MB";
        return Math.round(n / 1024) + " KB";
    }
    function pretty(path) { return String(path ?? "").startsWith(Config.home) ? "~" + path.slice(Config.home.length) : String(path ?? ""); }

    // ~/.local/bin is not on every session's PATH.
    function tool(argv) { return ["sh", "-c", 'PATH="$HOME/.local/bin:$PATH"; exec "$@"', "sh"].concat(argv); }
    function command(op, args, done) {
        // What belongs to Steam's and Heroic's downloads is ours to answer.
        if (op === "opened") Games.markSeen();
        if (op === "clear") Games.clear();
        if (Games.owns(args?.gid)) { Games.dismiss(args.gid); return; }
        if (!installed) return;
        runner.createObject(root, { command: tool(["downloads-ctl", op, JSON.stringify(args ?? {})]), done: done ?? null }).running = true;
    }
    Component {
        id: runner
        Process {
            id: call
            property var done: null
            stdout: StdioCollector { id: reply }
            onExited: code => {
                let answer = { ok: false, error: "downloads-ctl did not answer" };
                try { answer = JSON.parse(reply.text); } catch (e) {}
                root.error = answer.ok ? "" : answer.error;
                if (done) done(answer);
                snapshot.reload();
                call.destroy();
            }
        }
    }

    // section "" for the engine's keys, "ui" for ours.
    function set(section, key, value) {
        config.reload();
        config.waitForJob();
        const old = config.text();
        if (!old) { error = "Could not read the download settings"; return; }
        config.setText(ConfigFile.set(old, section, key, value));
        config.waitForJob();
        command("reload");
    }
    FileView { id: config; path: (Quickshell.env("XDG_CONFIG_HOME") || Config.home + "/.config") + "/downloads/config"; printErrors: false; blockAllReads: true }

    function chime() {
        if (ui.prompt_sound === false) return;
        const file = Config.path(ui.prompt_sound_file || "/usr/share/sounds/freedesktop/stereo/dialog-information.oga");
        Quickshell.execDetached(tool(["pw-play", file]));
    }

    function read(text) {
        let next;
        try { next = JSON.parse(text); } catch (e) { return; }
        snap = next;
        clock = Date.now();
        // Something new is ready for approval when the number moves; the first one read is only the baseline,
        // and 0 means the engine has restarted.
        const request = next.promptRequest ?? 0;
        const wanted = asked >= 0 && request !== asked && request > 0;
        asked = request;
        if (wanted) promptWanted();
    }
    FileView {
        id: snapshot
        path: Config.runtime + "/downloads.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.read(text())
        onLoadFailed: root.snap = null
    }
    // The engine replaces the file atomically; polling as well covers a watch lost to that, and a late start.
    Timer { interval: 1000; running: true; repeat: true; onTriggered: { snapshot.reload(); root.clock = Date.now(); } }
    Process { running: true; command: root.tool(["sh", "-c", "command -v downloads-ctl"]); onExited: code => root.present = code === 0 }
}
