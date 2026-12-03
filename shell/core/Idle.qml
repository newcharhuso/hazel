pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Wayland

// Locks, blanks and suspends after the computer has been left alone. Caffeine and programs that ask to
// stay awake (video players) hold all three off. Seconds are set in the config; 0 turns a step off.
Singleton {
    id: root

    property bool caffeine: false
    readonly property var times: Config.values.idle ?? ({})
    readonly property bool active: Config.standalone && Config.loaded && !caffeine

    function screens(on) { Quickshell.execDetached(["hyprctl", "dispatch", `hl.dsp.dpms({ action = "${on ? "enable" : "disable"}" })`]); }

    component Step: IdleMonitor {
        property real after: 0
        enabled: root.active && after > 0
        timeout: Math.max(after, 1)
        respectInhibitors: true
    }

    Step {
        after: root.times.lock ?? 300
        onIsIdleChanged: if (isIdle) Quickshell.execDetached([Config.lock])
    }
    Step {
        after: root.times.screenOff ?? 330
        property bool blanked: false
        onIsIdleChanged: {
            if (isIdle) { blanked = true; root.screens(false); }
            else if (blanked) { blanked = false; root.screens(true); }
        }
    }
    Step {
        after: root.times.suspend ?? 0
        onIsIdleChanged: if (isIdle) Quickshell.execDetached([Config.lock, "--suspend"])
    }
}
