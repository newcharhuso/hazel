import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.core
import qs.widgets

Menu {
    id: menu
    readonly property var battery: UPower.displayDevice
    readonly property bool present: battery?.isLaptopBattery ?? false
    title: present ? "Battery" : "Power"
    menuWidth: 320

    // What the machine is really doing, read back from it: a refused change must never look like a made one.
    property var now: ({ profile: "", service: false, open: "", core: "" })
    property string failure: ""
    property string wanted: ""
    readonly property bool locked: now.open === "0" // the system-wide boost switch is off: profiles cannot change
    readonly property bool boosting: now.open !== "0" && now.core === "1"
    function look() { reading.running = true; }
    Process {
        id: reading
        running: true
        command: ["sh", "-c", "c=/sys/devices/system/cpu/cpufreq; powerprofilesctl get 2>/dev/null || echo; systemctl cat ppd-noboost.service >/dev/null 2>&1 && echo yes || echo no; cat $c/boost 2>/dev/null || echo; cat $c/policy0/boost 2>/dev/null || echo"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.split("\n");
                menu.now = { profile: l[0] ?? "", service: l[1] === "yes", open: l[2] ?? "", core: l[3] ?? "" };
            }
        }
    }
    Timer { interval: 3000; running: true; repeat: true; onTriggered: menu.look() }
    Connections { target: PowerProfiles; function onProfileChanged() { menu.look(); } }

    function choose(name, title) {
        if (changing.running) return;
        failure = "";
        wanted = title;
        changing.exec(["sh", "-c", 'exec powerprofilesctl set "$1"', "sh", name]);
    }
    Process {
        id: changing
        stderr: StdioCollector { id: complaint }
        onExited: code => {
            if (code !== 0) menu.failure = "Could not switch to " + menu.wanted + ". " + (complaint.text.trim().split(": ").pop() || "The profile did not change.");
            menu.look();
        }
    }
    Process {
        id: flip
        property bool turningOn: false
        onExited: code => {
            menu.failure = code === 0 ? "" : "CPU boost could not be switched " + (turningOn ? "on." : "off.");
            settle.restart();
        }
    }
    Timer { id: settle; interval: 700; onTriggered: menu.look() }

    // Stopping short of full, which ages a battery more slowly, where the hardware can: either a "long life"
    // charge type or a threshold. Changing it takes permission, asked for by the password prompt.
    property var limit: ({ file: "", kind: "", on: false, at: 0 })
    Process {
        id: limiting
        running: true
        command: ["sh", "-c", 'for b in /sys/class/power_supply/*; do [ "$(cat "$b/type" 2>/dev/null)" = Battery ] || continue; if grep -q Long_Life "$b/charge_types" 2>/dev/null; then echo "types $b/charge_types"; cat "$b/charge_types"; exit; fi; if [ -r "$b/charge_control_end_threshold" ]; then echo "threshold $b/charge_control_end_threshold"; cat "$b/charge_control_end_threshold"; exit; fi; done']
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.split("\n"), head = l[0].split(" ");
                if (head.length < 2) return;
                const types = head[0] === "types";
                menu.limit = { file: head.slice(1).join(" "), kind: head[0], on: types ? l[1].includes("[Long_Life]") : Number(l[1]) < 100, at: types ? 0 : Number(l[1]) };
            }
        }
    }
    Timer { interval: 3000; running: true; repeat: true; onTriggered: limiting.running = true }
    function toggleLimit() {
        const value = limit.kind === "types" ? (limit.on ? "Standard" : "Long_Life") : (limit.on ? "100" : "80");
        // Detached, since the password prompt takes this menu's place.
        Quickshell.execDetached(["sh", "-c", 'if [ -w "$2" ]; then printf %s "$1" >"$2"; else pkexec sh -c \'printf %s "$1" >"$2"\' sh "$1" "$2"; fi || notify-send -a Hazel "The charge limit was not changed"', "sh", value, limit.file]);
    }

    function duration(s) { const m = Math.round(s / 60); return m >= 60 ? Math.floor(m / 60) + " h " + (m % 60) + " min" : m + " min"; }

    Column {
        width: parent.width
        spacing: 6
        visible: menu.present
        Label { text: menu.present ? Math.round(menu.battery.percentage * 100) + "% · " + UPowerDeviceState.toString(menu.battery.state) : "" }
        Level { width: parent.width; value: menu.battery?.percentage ?? 0; fill: Theme.ink }
        Label {
            font.pixelSize: 11; color: Theme.faded
            text: {
                if (!menu.present) return "";
                const b = menu.battery, parts = [];
                if (b.timeToFull > 0) parts.push(menu.duration(b.timeToFull) + " to full");
                else if (b.timeToEmpty > 0) parts.push(menu.duration(b.timeToEmpty) + " left");
                if (Math.abs(b.changeRate) > 0.05) parts.push(Math.abs(b.changeRate).toFixed(1) + " W");
                return parts.join("  ");
            }
        }
    }
    Repeater {
        model: [
            { profile: PowerProfile.Performance, name: "performance", title: "Performance", code: 0xEC45 },
            { profile: PowerProfile.Balanced, name: "balanced", title: "Balanced", code: 0xEBC2 },
            { profile: PowerProfile.PowerSaver, name: "power-saver", title: "Power saver", code: 0xED4F }
        ].filter(p => p.profile !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile)
        Entry {
            required property var modelData
            code: modelData.code
            title: modelData.title
            selected: menu.now.profile === modelData.name
            onClicked: menu.choose(modelData.name, modelData.title)
        }
    }
    Switch {
        visible: menu.limit.file !== ""
        title: "Limit charging"
        detail: !menu.limit.on ? "Off: charges to full" : menu.limit.at ? "Stops at " + menu.limit.at + "%" : "On: stops short of full"
        on: menu.limit.on
        onClicked: menu.toggleLimit()
    }
    Switch {
        visible: menu.present
        title: "Balanced on battery"
        detail: "The charger brings yours back"
        on: Store.autoProfile
        onClicked: Power.choose(!Store.autoProfile)
    }
    Entry {
        visible: menu.now.service
        code: 0xEB13
        title: "CPU boost"
        detail: menu.boosting ? "On" : menu.now.profile === "power-saver" ? "Off (power saver keeps it off)" : "Off"
        selected: menu.boosting
        onClicked: {
            if (flip.running) return;
            flip.turningOn = !menu.boosting;
            flip.exec([Quickshell.shellDir + "/hazel", "boost", flip.turningOn ? "on" : "off"]);
        }
    }
    Label {
        width: parent.width
        visible: text !== ""
        text: menu.locked ? (menu.failure ? menu.failure.split(". ")[0] + ". " : "") + "The CPU's system-wide boost switch is off, which blocks profile changes." : menu.failure
        wrapMode: Text.Wrap
        font.pixelSize: 11
        color: Theme.error
    }
    IconButton {
        visible: menu.locked
        label: "Turn the switch back on…"
        outline: true
        onClicked: Quickshell.execDetached(["pkexec", "sh", "-c", "echo 1 > /sys/devices/system/cpu/cpufreq/boost"])
    }
}
