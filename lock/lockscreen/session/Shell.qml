pragma ComponentBehavior: Bound
import QtQuick
import QtCore
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Pond.System

ShellRoot {
    id: root

    readonly property Session session: locker.item as Session

    function lock() {
        if (session && !session.holdsLock())
            locker.active = false;
        locker.active = true;
    }
    function lockAndSuspend() {
        lock();
        suspendWait.checks = 0;
        suspendWait.restart();
    }
    Component.onCompleted: {
        // Reloading a secure lock must never destroy its authentication state.
        Quickshell.watchFiles = false;
        if (Quickshell.env("POND_LOCK_NO_START") !== "1")
            lock();
    }

    SessionInfo { id: info }
    QtObject {
        id: network
        readonly property bool wifiConnected: Networking.wifiEnabled && Networking.wifiHardwareEnabled
            && Networking.devices.values.some(device => device.type === DeviceType.Wifi && device.connected)
    }
    FileView {
        id: dateTime
        // The system locale decides, unless "clock" in Hazel's config says otherwise.
        readonly property bool localeHour24: !/a/i.test(Qt.locale().timeFormat(Locale.ShortFormat))
        property bool hour24: localeHour24
        path: StandardPaths.writableLocation(StandardPaths.ConfigLocation) + "/hazel/config.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const choice = JSON.parse(text()).clock;
                hour24 = choice === "24" || (choice !== "12" && localeHour24);
            } catch (e) { console.warn("Hazel config:", e); }
        }
    }
    QtObject {
        id: power
        function shutdown() { Quickshell.execDetached(["/usr/bin/systemctl", "poweroff"]); }
        function reboot() { Quickshell.execDetached(["/usr/bin/systemctl", "reboot"]); }
        function suspend() { Quickshell.execDetached(["/usr/bin/systemctl", "suspend"]); }
    }
    Loader {
        id: locker
        active: false
        sourceComponent: Session {
            displayName: info.displayName
            wifiConnected: network.wifiConnected
            hour24: dateTime.hour24
            powerBackend: power
            presentationOutputs: (Quickshell.env("POND_LOCK_OUTPUTS") || "").split(",").filter(name => name.length > 0)
            onFinished: locker.active = false
        }
    }
    Timer {
        id: suspendWait
        property int checks: 0
        interval: 100
        repeat: true
        onTriggered: {
            if (root.session && root.session.secure) {
                stop();
                power.suspend();
            } else if (++checks > 30) {
                stop();
                console.warn("Session lock was not confirmed; refusing to suspend");
            }
        }
    }
    IpcHandler {
        target: "lockscreen"
        function lock(): void { root.lock(); }
        function lockAndSuspend(): void { root.lockAndSuspend(); }
        function isLocked(): bool { return locker.active; }
        function isSecure(): bool { return root.session !== null && root.session.secure; }
    }
}
