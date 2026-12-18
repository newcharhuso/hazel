pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Brightness and night light, per monitor. Brightness goes to the hardware where it can be reached: the
// backlight of a built-in panel, or DDC/CI (ddcutil) on an external one; otherwise the picture is dimmed in
// software. Night light, software dimming and the dimming of an idle computer are done by gamma.py.
Singleton {
    id: root

    readonly property var names: Quickshell.screens.map(s => s.name)
    function title(name) {
        if (internal(name)) return "Built-in display";
        return Quickshell.screens.find(s => s.name === name)?.model || name;
    }
    function internal(name) { return /^(eDP|LVDS|DSI)/.test(name); }

    property string backlight: "" // the device's name
    property real backlightMax: 1
    property real backlightValue: 1
    property bool backlightRead: false // the value above is a real one
    property var ddc: ({}) // monitor name to { bus, max, value }
    property var refused: [] // monitors whose colours another program holds
    property string error: ""
    property int watching: 0 // views showing brightness right now
    // The popup (Osd) is for changes made elsewhere, with the brightness keys or the like; one made from the menus is
    // in front of the user already. So it keeps quiet for a moment after the sidebar changed the backlight itself,
    // and what else changes brightness through here and wants the popup says so with `nudged`.
    property double quietUntil: 0
    signal nudged(real level)

    function method(name) {
        if (internal(name) && backlight) return "backlight";
        return ddc[name] ? "ddc" : "software";
    }
    function level(name) {
        const how = method(name);
        return how === "backlight" ? backlightValue : how === "ddc" ? ddc[name].value : Store.dim[name] ?? 1;
    }
    function setLevel(name, value) {
        for (const target of Store.syncBrightness ? names : [name]) setOne(target, value);
    }
    function setOne(name, value) {
        const how = method(name);
        value = Math.max(how === "software" ? 0.2 : 0.01, Math.min(1, value));
        if (how === "backlight") {
            quietUntil = Date.now() + 1500;
            backlightValue = value;
            dimmer.wanted = Math.round(value * 100);
            dimmer.next();
        } else if (how === "ddc") {
            const entry = Object.assign({}, ddc[name], { value: value });
            ddc = Object.assign({}, ddc, { [name]: entry });
            sender.queue[entry.bus] = Math.round(value * entry.max);
            sender.next();
        } else {
            Store.dim = Object.assign({}, Store.dim, { [name]: value });
            saving.restart();
        }
    }
    function syncBrightness(on, from) {
        Store.syncBrightness = on;
        if (on) setLevel(from, level(from));
        saving.restart();
    }

    // ---- night light
    readonly property bool nightAny: names.some(n => night(n).on)
    function night(name) { return Object.assign({ on: false, temp: 4000 }, Store.night[name]); }
    function setNight(name, change) {
        const wanted = Object.assign(night(name), change);
        const all = Object.assign({}, Store.night);
        for (const target of Store.syncNight ? names : [name]) all[target] = wanted;
        Store.night = all;
        saving.restart();
    }
    function toggleNight() {
        const on = !nightAny, all = Object.assign({}, Store.night);
        for (const name of names) all[name] = Object.assign(night(name), { on: on });
        Store.night = all;
        saving.restart();
    }
    function syncNight(on, from) {
        Store.syncNight = on;
        if (on) setNight(from, {});
        saving.restart();
    }
    Timer { id: saving; interval: 500; onTriggered: Store.save() }

    // ---- the colour helper, running only while a monitor is tinted or dimmed in software
    readonly property var colours: {
        const out = {};
        for (const name of names) {
            // Idle dimming is laid over the picture, so the brightness chosen for a screen is left as it is.
            const n = night(name), dim = (method(name) === "software" ? Store.dim[name] ?? 1 : 1) * (Idle.dimming ? Idle.dimLevel : 1);
            if (n.on || dim < 1) out[name] = { temp: n.on ? n.temp : 6500, dim: dim };
        }
        return out;
    }
    readonly property bool tinting: Config.standalone && Store.ready && Object.keys(colours).length > 0
    property int failures: 0
    function paint() {
        if (!tinting) { gamma.running = false; refused = []; failures = 0; error = ""; return; }
        if (!gamma.running) gamma.running = true;
        else gamma.write(JSON.stringify(colours) + "\n");
    }
    onColoursChanged: paint()
    onTintingChanged: paint()
    Process {
        id: gamma
        command: ["/usr/bin/python3", "-I", Quickshell.shellDir + "/gamma.py"]
        stdinEnabled: true
        onStarted: write(JSON.stringify(root.colours) + "\n")
        stdout: SplitParser {
            onRead: line => { try { root.refused = JSON.parse(line).refused; root.failures = 0; } catch (e) {} }
        }
        stderr: SplitParser { onRead: line => root.error = "Night light: " + line }
        onExited: if (root.tinting && ++root.failures < 4) again.restart()
    }
    Timer { id: again; interval: 2000; onTriggered: root.paint() }

    // ---- the hardware
    function look() {
        if (backlight) shine.reload();
        if (!finder.running) finder.running = true;
    }
    Process {
        running: true
        command: ["sh", "-c", "for d in /sys/class/backlight/*; do [ -e \"$d/brightness\" ] && basename \"$d\" && cat \"$d/max_brightness\" && break; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.trim().split("\n");
                if (l.length < 2) return;
                root.backlightMax = Number(l[1]) || 1;
                root.backlight = l[0];
            }
        }
    }
    FileView {
        id: shine
        path: root.backlight ? "/sys/class/backlight/" + root.backlight + "/brightness" : ""
        printErrors: false
        onLoaded: {
            if (dimmer.running) return;
            root.backlightValue = Number(text()) / root.backlightMax;
            root.backlightRead = true;
        }
    }
    // The kernel announces backlight changes, so there is no need to keep looking; udevadm passes them on.
    // Without it, look often enough for the volume-style popup to feel immediate.
    property bool announced: true
    Process {
        running: root.backlight !== "" && root.announced
        command: ["sh", "-c", "command -v udevadm >/dev/null || exit 3; set -- udevadm monitor --udev --subsystem-match=backlight; command -v setpriv >/dev/null && exec setpriv --pdeathsig TERM \"$@\"; exec \"$@\""]
        stdout: SplitParser { onRead: line => { if (line.includes("change")) shine.reload(); } }
        onExited: root.announced = false
    }
    Timer { interval: root.announced ? 30000 : 300; running: root.backlight !== ""; repeat: true; onTriggered: shine.reload() }
    Process {
        id: dimmer
        property int wanted: -1
        function next() {
            if (running || wanted < 0) return;
            exec(["brightnessctl", "-q", "-d", root.backlight, "set", wanted + "%"]);
            wanted = -1;
        }
        onExited: code => { root.error = code === 0 ? "" : "The backlight could not be set."; next(); }
    }
    // Which external monitors answer over DDC/CI, and how bright each one is: "name bus value max".
    Process {
        id: finder
        command: ["sh", "-c", "command -v ddcutil >/dev/null || exit 0; ddcutil detect --brief 2>/dev/null | awk '/^Display/{ok=1} /^Invalid/{ok=0} /^$/{ok=0} ok&&/I2C bus/{sub(\".*i2c-\",\"\");bus=$0} ok&&/DRM.connector/{sub(\".*card[0-9]+-\",\"\");print $0, bus}' | while read -r name bus; do set -- $(ddcutil --bus \"$bus\" getvcp 10 --brief 2>/dev/null); [ \"$3\" = C ] && echo \"$name $bus $4 $5\"; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (sender.running || Object.keys(sender.queue).length) return;
                const found = {};
                for (const line of text.trim().split("\n")) {
                    const f = line.split(" ");
                    if (f.length === 4 && !root.internal(f[0])) found[f[0]] = { bus: f[1], max: Number(f[3]) || 100, value: Number(f[2]) / (Number(f[3]) || 100) };
                }
                root.ddc = found;
            }
        }
    }
    // Monitors are slow to take a value: only the latest one asked for is sent.
    Process {
        id: sender
        property var queue: ({})
        function next() {
            const bus = Object.keys(queue)[0];
            if (running || bus === undefined) return;
            const value = queue[bus];
            delete queue[bus];
            exec(["timeout", "8", "ddcutil", "--bus", bus, "setvcp", "10", String(value), "--noverify"]);
        }
        onExited: code => {
            root.error = code === 0 ? "" : "The monitor did not take the new brightness.";
            next();
            if (code !== 0) root.look();
        }
    }
    Timer { id: plugged; interval: 2500; running: true; onTriggered: root.look() }
    onNamesChanged: plugged.restart()
}
