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
    Component.onCompleted: {
        // Reloading a secure lock must never destroy its authentication state.
        Quickshell.watchFiles = false;
        if (Quickshell.env("POND_LOCK_NO_START") !== "1")
            lock();
    }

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
    BlinkChoice { id: blink }
    QtObject {
        id: power
        function shutdown() { Quickshell.execDetached(["/usr/bin/systemctl", "poweroff"]); }
        function reboot() { Quickshell.execDetached(["/usr/bin/systemctl", "reboot"]); }
    }
    Loader {
        id: locker
        active: false
        sourceComponent: Session {
            wifiConnected: network.wifiConnected
            hour24: dateTime.hour24
            blinks: blink.blinks
            blinkColor: blink.colour
            powerBackend: power
            presentationOutputs: (Quickshell.env("POND_LOCK_OUTPUTS") || "").split(",").filter(name => name.length > 0)
            onFinished: locker.active = false
        }
    }
    IpcHandler {
        target: "lockscreen"
        function lock(): void { root.lock(); }
        function isLocked(): bool { return locker.active; }
        function isSecure(): bool { return root.session !== null && root.session.secure; }
    }
}
