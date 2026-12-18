pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Load, temperatures, power drawn, and who is listening or watching.
Singleton {
    id: root

    property var stats: ({})
    property var nvidia: null // the load of an NVIDIA card beside another one, only while it is in use
    readonly property bool nvidiaAlone: nvidiaQuery.alone
    property var privacy: ({ mic: [], camera: [], screen: [] })
    property bool phone: false // KDE Connect is installed
    property int phoneCharge: -1 // the paired phone's battery, -1 when none is reachable
    property bool phoneCharging: false
    property int watching: 0 // views that show the load right now; the graphics card is sampled only then
    readonly property string scripts: Quickshell.shellDir + "/"

    Process { running: true; command: ["sh", "-c", "command -v kdeconnect-cli"]; onExited: code => root.phone = code === 0 }
    // Asked every minute, and not while the sidebar has no phone icon to put it on.
    Process {
        id: phoneBattery
        command: ["/usr/bin/python3", "-I", root.scripts + "phone.py", "battery"]
        stdout: StdioCollector {
            onStreamFinished: {
                let found = {};
                try { found = JSON.parse(text); } catch (e) {}
                root.phoneCharge = found.charge ?? -1;
                root.phoneCharging = found.charging ?? false;
            }
        }
    }
    Timer { interval: 60000; running: root.phone; repeat: true; triggeredOnStart: true; onTriggered: if (!phoneBattery.running) phoneBattery.running = true }

    // Where the load can be read. Found once: reading the files then costs no new process.
    property var sources: ({})
    Process {
        id: finding
        running: true
        command: ["sh", "-c", "for c in /sys/class/drm/card[0-9]*; do case $c in *-*) continue;; esac; [ \"$(cat $c/device/vendor)\" = 0x10de ] && echo nv $c/device/power/runtime_status; [ -r $c/device/gpu_busy_percent ] && echo busy $c/device/gpu_busy_percent; done; for h in /sys/class/hwmon/hwmon*; do case $(cat $h/name) in k10temp|coretemp) echo cpu $h/temp1_input;; amdgpu|i915) echo gpu $h/temp1_input;; esac; [ \"$(cat $h/name)\" = amdgpu ] && ! grep -qs vddnb $h/in1_label && for p in $h/power1_average $h/power1_input; do [ -r $p ] && { echo draw $p; break; }; done; done; for r in /sys/class/powercap/intel-rapl:*; do case $r in *:*:*) continue;; esac; [ -r $r/energy_uj ] && grep -qs package $r/name && { echo energy $r/energy_uj; break; }; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = {};
                for (const line of text.trim().split("\n")) {
                    const f = line.split(" ");
                    if (f.length === 2) found[f[0]] = f[1];
                }
                root.sources = found;
                if (root.watching > 0) root.sample();
            }
        }
    }
    component Reading: FileView { blockAllReads: true; printErrors: false }
    Reading { id: processor; path: "/proc/stat" }
    Reading { id: memoryUse; path: "/proc/meminfo" }
    Reading { id: processorHeat; path: root.sources.cpu ?? "" }
    Reading { id: graphicsHeat; path: root.sources.gpu ?? "" }
    Reading { id: graphicsBusy; path: root.sources.busy ?? "" }
    Reading { id: nvidiaState; path: root.sources.nv ?? "" }
    // The processor keeps count of energy used; its power is how fast that rises. Many systems let only root read it.
    Reading { id: processorEnergy; path: root.sources.energy ?? "" }
    Reading { id: graphicsDraw; path: root.sources.draw ?? "" }
    property var counted: null
    function read(file) {
        if (!file.path.toString()) return "";
        file.reload();
        return file.text().trim();
    }
    property var last: null
    function sample() {
        const out = {};
        const v = read(processor).split("\n")[0].split(/\s+/).slice(1).map(Number);
        if (v.length > 4) {
            const total = v.reduce((a, b) => a + b, 0), idle = v[3] + v[4];
            if (last) out.cpu = 100 * (1 - (idle - last.idle) / Math.max(total - last.total, 1));
            last = { total: total, idle: idle };
        }
        const table = read(memoryUse);
        const amount = name => Number(table.match(new RegExp("^" + name + ":\\s+(\\d+)", "m"))?.[1] ?? 0);
        if (amount("MemTotal")) out.ram = 100 * (1 - amount("MemAvailable") / amount("MemTotal"));
        const energy = Number(read(processorEnergy)), now = Date.now(), draw = Number(read(graphicsDraw));
        if (energy) {
            // Not over a pause, nor when the counter has started again.
            if (counted && now - counted.when > 500 && now - counted.when < 6000 && energy >= counted.energy)
                out.cpuWatts = (energy - counted.energy) / (now - counted.when) / 1000;
            counted = { energy: energy, when: now };
        }
        if (draw) out.gpuWatts = draw / 1000000;
        const cpuHeat = read(processorHeat), gpuHeat = read(graphicsHeat), busy = read(graphicsBusy), card = read(nvidiaState);
        if (cpuHeat) out.cpuTemp = Number(cpuHeat) / 1000;
        if (gpuHeat) out.gpuTemp = Number(gpuHeat) / 1000;
        if (busy) out.gpu = Number(busy);
        // Sensors are numbered anew when a driver reloads.
        if ((sources.cpu && !cpuHeat) || (sources.gpu && !gpuHeat)) finding.running = true;
        // An NVIDIA card alone is the machine's graphics card and is always shown. Beside another
        // one it is only asked while awake, since asking a sleeping card wakes it.
        nvidiaQuery.alone = card !== "" && !sources.busy && !sources.gpu;
        if (nvidiaQuery.alone && nvidia) { out.gpu = nvidia.usage; out.gpuTemp = nvidia.temp; out.gpuWatts = nvidia.watts; }
        stats = out;
        if (card === "" || card === "suspended" || card === "suspending") {
            nvidia = null;
            nvidiaQuery.rest = 0;
            nvidiaQuery.idle = 0;
        } else if (Date.now() >= nvidiaQuery.rest) nvidiaQuery.running = true;
    }
    Process {
        id: nvidiaQuery
        property bool alone: false
        property int idle: 0 // samples in a row with nothing using the card
        property double rest: 0 // not asked before this, so that an unused card can go to sleep
        command: ["timeout", "3", "nvidia-smi", "--query-gpu=utilization.gpu,temperature.gpu,memory.used,power.draw", "--format=csv,noheader,nounits"]
        stdout: StdioCollector {
            onStreamFinished: {
                const v = text.split("\n")[0].split(",").map(Number);
                // Some cards do not report their power.
                if (v.length < 4 || v.slice(0, 3).some(isNaN)) { root.nvidia = null; nvidiaQuery.rest = Date.now() + 30000; return; }
                // Busy, or holding more video memory than the idle driver does.
                if (nvidiaQuery.alone || v[0] > 0 || v[2] > 64) {
                    nvidiaQuery.idle = 0;
                    root.nvidia = { usage: v[0], temp: v[1], watts: isNaN(v[3]) ? undefined : v[3] };
                } else if (++nvidiaQuery.idle >= 2 || !root.nvidia) {
                    nvidiaQuery.idle = 0;
                    nvidiaQuery.rest = Date.now() + 30000;
                    root.nvidia = null;
                }
            }
        }
    }
    Timer { interval: 2000; running: root.watching > 0; repeat: true; triggeredOnStart: true; onTriggered: root.sample() }

    Process {
        running: true
        command: ["/usr/bin/python3", "-I", root.scripts + "privacy.py"]
        stdout: SplitParser {
            onRead: line => {
                try { root.privacy = JSON.parse(line); } catch (e) {}
            }
        }
    }
}
