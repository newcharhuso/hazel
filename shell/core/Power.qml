pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

// If asked to (a switch in the battery menu): balanced when the charger is pulled, and the profile from
// before when it returns. It acts only at that moment, so a profile chosen afterwards stays. Power saver
// is left alone, since it saves more than balanced does.
Singleton {
    id: root

    readonly property var battery: UPower.displayDevice
    readonly property bool present: (battery?.ready ?? false) && battery.isLaptopBattery
    readonly property string source: !present ? "" : UPower.onBattery ? "battery" : "mains"
    readonly property bool automatic: Config.standalone && Store.ready && Store.autoProfile

    function choose(on) {
        Store.autoProfile = on;
        Store.powerSource = "";
        Store.powerBefore = "";
        Store.save();
        if (on) settle.restart();
    }
    onSourceChanged: settle.restart()
    onAutomaticChanged: settle.restart()
    // The battery's state flickers while a plug goes in or out.
    Timer { id: settle; interval: 1500; onTriggered: root.apply() }

    function apply() {
        if (!automatic || source === "" || source === Store.powerSource) return;
        if (change.running) { settle.restart(); return; }
        change.to = source;
        change.exec(["sh", "-c", 'now=$(powerprofilesctl get) || exit 1; '
            + 'if [ "$1" = battery ]; then [ "$now" = performance ] || exit 0; powerprofilesctl set balanced && echo "$now"; '
            + 'elif [ -n "$2" ] && [ "$now" = balanced ]; then powerprofilesctl set "$2"; fi',
            "sh", source, Store.powerBefore]);
    }
    Process {
        id: change
        property string to: ""
        stdout: StdioCollector { id: said }
        onExited: code => {
            if (code !== 0) {
                Quickshell.execDetached(["notify-send", "-a", "Hazel", "The power profile could not be switched"]);
                return;
            }
            Store.powerSource = to;
            Store.powerBefore = to === "battery" ? said.text.trim() : "";
            Store.save();
        }
    }
}
