// Resident Hazel locker: waits for `lock` over IPC and locks before sleep.
import QtQuick
import Quickshell
import Quickshell.Io
import Pond.System
import "session" as Session

Session.Shell {
    Logind {
        id: logind
        Component.onCompleted: sleepInhibited = true
        onPreparingForSleepChanged: {
            if (preparingForSleep)
                beforeSleep.running = true;
            else
                sleepInhibited = true;
        }
    }
    Process {
        id: beforeSleep
        command: [Quickshell.env("HOME") + "/.local/share/hazel-lock/lock"]
        onExited: logind.sleepInhibited = false
    }
}
