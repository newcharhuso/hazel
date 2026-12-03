pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Mullvad VPN through its own command-line tool; its service does the work, no window needed. Everything
// shown is read back from the service, so a refused command never looks like a done one.
Singleton {
    id: root

    property bool installed: false
    property var status: null // `mullvad status --json`, null while the service doesn't answer
    property bool autoConnect: false
    property bool lockdown: false
    property var places: [] // { name, country, city } to connect through, city "" for a whole country
    property string error: ""
    readonly property string state: status?.state ?? "unknown"
    readonly property bool connected: state === "connected"
    readonly property bool busy: state === "connecting" || state === "disconnecting"
    readonly property var location: status?.details?.location ?? null
    readonly property string summary: {
        if (state === "unknown") return "The Mullvad service isn't answering";
        const l = location, place = l ? [l.city, l.country].filter(x => x).join(", ") : "";
        if (state === "connected") return [place, l?.hostname].filter(x => x).join("  ·  ");
        if (state === "connecting") return "Connecting…";
        if (state === "disconnecting") return "Disconnecting…";
        if (state === "error") return "Blocked: the tunnel could not be set up";
        return lockdown ? "Disconnected: internet is blocked" : "Disconnected: traffic is not protected";
    }

    function tool(args) { return ["sh", "-c", 'PATH="$HOME/.local/bin:$PATH"; exec "$@"', "sh", "mullvad"].concat(args); }
    function refresh() { if (installed) reader.running = true; }
    function run(args) {
        if (runner.running) return;
        error = "";
        runner.exec(tool(args));
    }
    function toggle() { run([state === "connected" || state === "connecting" ? "disconnect" : "connect"]); }
    function loadPlaces() { if (installed && !places.length) lister.running = true; }

    Process { running: true; command: ["sh", "-c", 'PATH="$HOME/.local/bin:$PATH"; command -v mullvad']; onExited: code => { root.installed = code === 0; root.refresh(); } }
    Process {
        id: reader
        command: ["sh", "-c", 'PATH="$HOME/.local/bin:$PATH"; mullvad status --json || echo; mullvad auto-connect get; mullvad lockdown-mode get']
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                try { root.status = JSON.parse(lines[0]); } catch (e) { root.status = null; }
                root.autoConnect = /^Autoconnect:\s*on/m.test(text);
                root.lockdown = /^Block traffic.*:\s*on/m.test(text);
            }
        }
    }
    Process {
        id: runner
        stderr: StdioCollector { id: complaint }
        onExited: code => {
            if (code !== 0) root.error = complaint.text.trim().split("\n")[0] || "Mullvad refused that";
            root.refresh();
        }
    }
    // The service announces every change of the tunnel.
    Process {
        id: events
        running: root.installed
        // setpriv, where there is one, ends the listener with the shell even if the shell is killed.
        command: ["sh", "-c", 'PATH="$HOME/.local/bin:$PATH"; command -v setpriv >/dev/null && exec setpriv --pdeathsig TERM "$(command -v mullvad)" status listen; exec mullvad status listen']
        stdout: SplitParser { onRead: settle.restart() }
    }
    Timer { id: settle; interval: 150; onTriggered: root.refresh() }
    // Settings changed elsewhere, and a listener that ended with a restarted service.
    Timer { interval: 30000; running: root.installed; repeat: true; onTriggered: { events.running = true; root.refresh(); } }
    Process {
        id: lister
        command: root.tool(["relay", "list"])
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                let country = null;
                for (const line of text.split("\n")) {
                    let m = /^(\S.*?) \(([a-z]{2})\)\s*$/.exec(line);
                    if (m) { country = { name: m[1], code: m[2] }; out.push({ name: country.name, country: country.code, city: "" }); continue; }
                    m = /^\t(\S.*?) \(([a-z0-9]+)\) @/.exec(line);
                    if (m && country) out.push({ name: m[1] + ", " + country.name, country: country.code, city: m[2] });
                }
                root.places = out;
            }
        }
    }
}
