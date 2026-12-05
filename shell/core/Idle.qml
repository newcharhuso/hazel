pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Wayland

// Dims, locks, blanks and suspends after the computer has been left alone. Caffeine and programs that ask
// to stay awake (video players) hold all four off. Seconds are chosen in the Displays menu or set in the
// config ("idle"); 0 turns a step off.
Singleton {
    id: root

    property bool caffeine: false
    readonly property var times: Config.values.idle ?? ({})
    readonly property bool active: Config.standalone && Config.loaded && !caffeine

    readonly property var standard: ({ dim: 240, lock: 300, screenOff: 360, suspend: 0, dimLevel: 0.35 })
    function value(name) {
        const n = Number(Store.idle[name] ?? times[name] ?? standard[name]);
        return isFinite(n) && n >= 0 ? n : standard[name];
    }
    function choose(name, n) {
        Store.idle = Object.assign({}, Store.idle, { [name]: n });
        Store.save();
    }
    // Every screen darkens while this holds (see Displays); any input ends it.
    readonly property bool dimming: active && fade.isIdle
    readonly property real dimLevel: Math.max(0.1, Math.min(value("dimLevel"), 0.9))

    function screens(on) { Quickshell.execDetached(["hyprctl", "dispatch", `hl.dsp.dpms({ action = "${on ? "enable" : "disable"}" })`]); }

    component Step: IdleMonitor {
        property real after: 0
        enabled: root.active && after > 0
        timeout: Math.max(after, 1)
        respectInhibitors: true
    }

    Step { id: fade; after: root.value("dim") }
    Step {
        after: root.value("lock")
        onIsIdleChanged: if (isIdle) Quickshell.execDetached(Config.locking())
    }
    Step {
        after: root.value("screenOff")
        property bool blanked: false
        onIsIdleChanged: {
            if (isIdle) { blanked = true; root.screens(false); }
            else if (blanked) { blanked = false; root.screens(true); }
        }
    }
    Step {
        after: root.value("suspend")
        onIsIdleChanged: if (isIdle) Quickshell.execDetached(Config.locking("--suspend"))
    }
}
