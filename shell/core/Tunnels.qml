pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Every VPN there is: Mullvad (Vpn) and those vpns.py finds. States are always read back, never assumed.
Singleton {
    id: root

    property var others: [] // { key, name, kind, state, detail }
    property string working: "" // the key being connected or disconnected
    property string error: ""
    property string errorKey: "" // which VPN the error is about
    property var signIn: null // { key, ask, options, secret, note, status } while one is being signed in to
    property int watching: 0 // menus showing them: read more often then
    readonly property string helper: Quickshell.shellDir + "/vpns.py"

    readonly property bool installed: Vpn.installed || others.length > 0
    readonly property var up: others.filter(v => v.state === "connected")
    readonly property bool connected: Vpn.connected || up.length > 0
    readonly property bool busy: !connected && (working !== "" || signIn?.status !== undefined || Vpn.busy || others.some(v => v.state === "connecting"))
    // Whether being without is worth a warning: with Mullvad it is meant to be on, a work VPN is not.
    readonly property bool badge: connected || busy || (Vpn.installed && Vpn.state !== "unknown")
    readonly property string place: up.length ? up[0].name : Vpn.connected ? Vpn.location?.city ?? "Connected" : ""
    readonly property string summary: {
        const names = (Vpn.connected ? ["Mullvad, " + Vpn.summary] : []).concat(up.map(v => v.name));
        if (names.length) return names.join("  ·  ");
        if (busy) return "Connecting…";
        return Vpn.installed ? Vpn.summary : "Not connected";
    }

    function refresh() { if (!reader.running) reader.running = true; }
    // OpenConnect asks questions, which are shown in its cell (see vpns.py login).
    function startSignIn(key) {
        if (login.running) return;
        error = "";
        errorKey = key;
        signIn = { key: key, status: "Starting…" };
        login.command = ["python3", helper, "login", key];
        login.running = true;
    }
    function answer(text) {
        if (!signIn?.ask) return;
        signIn = { key: signIn.key, status: "Signing in…" };
        login.write(text + "\n");
    }
    function cancelSignIn() {
        signIn = null;
        login.running = false;
    }
    Process {
        id: login
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                if (!root.signIn) return;
                let said;
                try { said = JSON.parse(line); } catch (e) { return; }
                if (said.failed !== undefined) { root.error = said.failed; return; }
                root.signIn = Object.assign({ key: root.signIn.key }, said);
            }
        }
        onExited: code => {
            if (code !== 0 && root.signIn && !root.error) root.error = "The sign-in stopped";
            root.signIn = null;
            root.refresh();
        }
    }
    function switchTo(key, on) {
        if (on && others.find(v => v.key === key)?.kind === "OpenConnect") {
            if (Store.vpn !== key) { Store.vpn = key; Store.save(); }
            startSignIn(key);
            return;
        }
        if (switcher.running) return;
        error = "";
        errorKey = key;
        working = key;
        if (on && Store.vpn !== key) { Store.vpn = key; Store.save(); }
        switcher.exec(["python3", helper, on ? "up" : "down", key]);
    }
    function setUp(key) { change(key, ["setup", key]); }
    property bool canAdd: false // NetworkManager is there to add VPNs to
    property bool canSignIn: false // and can make OpenConnect ones
    function change(key, words) {
        if (switcher.running) return;
        error = "";
        errorKey = key;
        working = key;
        switcher.exec(["python3", helper].concat(words));
    }
    function add(protocol, server) { change("add", ["add", protocol, server]); }
    function bring() { change("import", ["import"]); }
    function remove(key) { change(key, ["remove", key]); }
    Process {
        running: true
        command: ["python3", root.helper, "can-add"]
        stdout: StdioCollector { id: able }
        onExited: code => {
            root.canAdd = code === 0;
            root.canSignIn = code === 0 && able.text.includes("true");
        }
    }
    // The one button: take down what is up, else connect the one last used here, else Mullvad, else the first.
    function toggle() {
        if (Vpn.connected || Vpn.state === "connecting") { Vpn.toggle(); return; }
        const live = up[0] ?? others.find(v => v.state === "connecting");
        if (live) { switchTo(live.key, false); return; }
        const ready = others.filter(v => v.state === "disconnected"), last = ready.find(v => v.key === Store.vpn);
        if (last) switchTo(last.key, true);
        else if (Vpn.installed) Vpn.toggle();
        else if (ready.length) switchTo(ready[0].key, true);
    }

    Component.onCompleted: refresh()
    Process {
        id: reader
        command: ["python3", root.helper, "list"]
        stdout: StdioCollector {
            property string last: ""
            onStreamFinished: {
                if (text === last) return; // unchanged: leave the rows as they are
                last = text;
                try { root.others = JSON.parse(text); }
                catch (e) { console.warn("VPN list:", e); }
            }
        }
    }
    Process {
        id: switcher
        stderr: StdioCollector { id: complaint }
        onExited: code => {
            if (code !== 0) root.error = complaint.text.trim() || "That was refused";
            root.working = "";
            root.refresh();
        }
    }
    // NetworkManager announces its changes; the other programs have to be asked.
    Process {
        id: events
        running: true
        // setpriv, where there is one, ends the listener with the shell even if the shell is killed.
        command: ["sh", "-c", 'command -v nmcli >/dev/null || exit 0; command -v setpriv >/dev/null && exec setpriv --pdeathsig TERM nmcli monitor; exec nmcli monitor']
        stdout: SplitParser { onRead: settle.restart() }
    }
    Timer { id: settle; interval: 600; onTriggered: root.refresh() }
    Timer { interval: root.watching > 0 ? 4000 : 30000; running: true; repeat: true; onTriggered: root.refresh() }
}
