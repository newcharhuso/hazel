pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Load, temperatures, and who is listening or watching.
Singleton {
    id: root

    property var stats: ({})
    property var nvidia: null // the load of an NVIDIA card beside another one, only while it is in use
    readonly property bool nvidiaAlone: nvidiaQuery.alone
    property var privacy: ({ mic: [], camera: [], screen: [] })
    property bool phone: false // KDE Connect is installed
    property int watching: 0 // views that show the load right now; the graphics card is sampled only then
    readonly property string scripts: Quickshell.shellDir + "/../sidebar/"

    Process { running: true; command: ["sh", "-c", "command -v kdeconnect-cli"]; onExited: code => root.phone = code === 0 }

    Process {
        id: load
        property var last: null
        command: ["sh", "-c", "head -1 /proc/stat; grep -E 'MemTotal|MemAvailable' /proc/meminfo; for c in /sys/class/drm/card[0-9]*; do case $c in *-*) continue;; esac; [ \"$(cat $c/device/vendor)\" = 0x10de ] && echo nv $(cat $c/device/power/runtime_status); done; for h in /sys/class/hwmon/hwmon*; do n=$(cat $h/name); case $n in k10temp|coretemp) echo cpu $(cat $h/temp1_input);; amdgpu|i915) echo gpu $(cat $h/temp1_input);; esac; done; cat /sys/class/drm/card*/device/gpu_busy_percent 2>/dev/null | head -1 | sed 's/^/busy /'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = {};
                let total = 0, memory = 0, free = 0, card = "";
                for (const line of text.split("\n")) {
                    const f = line.trim().split(/\s+/);
                    if (f[0] === "cpu" && f.length > 4) {
                        const v = f.slice(1).map(Number);
                        total = v.reduce((a, b) => a + b, 0);
                        const idle = v[3] + v[4];
                        if (load.last) out.cpu = 100 * (1 - (idle - load.last.idle) / Math.max(total - load.last.total, 1));
                        load.last = { total: total, idle: idle };
                    } else if (f[0] === "nv") card = f[1];
                    else if (f[0] === "cpu") out.cpuTemp = Number(f[1]) / 1000;
                    else if (f[0] === "gpu") out.gpuTemp = Number(f[1]) / 1000;
                    else if (f[0] === "busy") out.gpu = Number(f[1]);
                    else if (f[0] === "MemTotal:") memory = Number(f[1]);
                    else if (f[0] === "MemAvailable:") free = Number(f[1]);
                }
                if (memory) out.ram = 100 * (1 - free / memory);
                // An NVIDIA card alone is the machine's graphics card and is always shown. Beside another
                // one it is only asked while awake, since asking a sleeping card wakes it.
                nvidiaQuery.alone = card !== "" && out.gpu === undefined && out.gpuTemp === undefined;
                if (nvidiaQuery.alone && root.nvidia) { out.gpu = root.nvidia.usage; out.gpuTemp = root.nvidia.temp; }
                root.stats = out;
                if (card === "" || card === "suspended" || card === "suspending") {
                    root.nvidia = null;
                    nvidiaQuery.rest = 0;
                    nvidiaQuery.idle = 0;
                } else if (Date.now() >= nvidiaQuery.rest) nvidiaQuery.running = true;
            }
        }
    }
    Process {
        id: nvidiaQuery
        property bool alone: false
        property int idle: 0 // samples in a row with nothing using the card
        property double rest: 0 // not asked before this, so that an unused card can go to sleep
        command: ["timeout", "3", "nvidia-smi", "--query-gpu=utilization.gpu,temperature.gpu,memory.used", "--format=csv,noheader,nounits"]
        stdout: StdioCollector {
            onStreamFinished: {
                const v = text.split("\n")[0].split(",").map(Number);
                if (v.length < 3 || v.some(isNaN)) { root.nvidia = null; nvidiaQuery.rest = Date.now() + 30000; return; }
                // Busy, or holding more video memory than the idle driver does.
                if (nvidiaQuery.alone || v[0] > 0 || v[2] > 64) {
                    nvidiaQuery.idle = 0;
                    root.nvidia = { usage: v[0], temp: v[1] };
                } else if (++nvidiaQuery.idle >= 2 || !root.nvidia) {
                    nvidiaQuery.idle = 0;
                    nvidiaQuery.rest = Date.now() + 30000;
                    root.nvidia = null;
                }
            }
        }
    }
    Timer { interval: 2000; running: root.watching > 0; repeat: true; triggeredOnStart: true; onTriggered: load.running = true }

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
