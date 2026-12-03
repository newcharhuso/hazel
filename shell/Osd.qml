import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import qs.core
import qs.widgets

// A short-lived bar at the bottom of the screen when the volume or the backlight changes.
Scope {
    id: root

    property int code: 0
    property real value: 0
    property bool showing: false
    property bool armed: false // the first readings are not changes
    readonly property var sink: Pipewire.defaultAudioSink
    property string backlight: ""
    property real last: -1

    PwObjectTracker { objects: [root.sink] }
    Timer { interval: 1500; running: true; onTriggered: root.armed = true }
    Timer { id: hide; interval: 1400; onTriggered: root.showing = false }
    function show(icon, level) {
        if (!armed) return;
        code = icon;
        value = level;
        showing = true;
        hide.restart();
    }
    function volume() {
        if (sink?.audio) show(sink.audio.muted ? 0xF1C3 : 0xEB51, sink.audio.volume);
    }
    onSinkChanged: { armed = false; settle.restart(); }
    Timer { id: settle; interval: 600; onTriggered: root.armed = true }
    Connections {
        target: root.sink?.audio ?? null
        function onVolumeChanged() { root.volume(); }
        function onMutedChanged() { root.volume(); }
    }

    Process {
        running: true
        command: ["sh", "-c", "for d in /sys/class/backlight/*; do [ -e \"$d/brightness\" ] && echo \"$d\" && break; done"]
        stdout: StdioCollector { onStreamFinished: root.backlight = text.trim() }
    }
    FileView { id: limit; path: root.backlight ? root.backlight + "/max_brightness" : ""; blockLoading: true; printErrors: false }
    FileView {
        id: level
        path: root.backlight ? root.backlight + "/brightness" : ""
        printErrors: false
        onLoaded: {
            const now = Number(text()) / (Number(limit.text()) || 1);
            if (root.last >= 0 && Math.abs(now - root.last) > 0.001) root.show(0xEB7E, now);
            root.last = now;
        }
    }
    // sysfs files report no changes, so look.
    Timer { interval: 250; running: root.backlight !== ""; repeat: true; onTriggered: level.reload() }

    LazyLoader {
        active: root.showing
        PanelWindow {
            screen: Quickshell.screens.find(s => s.name === (Quickshell.env("HAZEL_MONITOR") || Hyprland.focusedMonitor?.name)) ?? Quickshell.screens[0]
            anchors.bottom: true
            margins.bottom: 80
            exclusionMode: ExclusionMode.Ignore
            implicitWidth: 280
            implicitHeight: 48
            color: "transparent"
            mask: Region {}
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "hazel-shell"
            id: osd
            Rectangle {
                anchors.fill: parent
                layer.enabled: Config.supersample(osd.screen)
                layer.smooth: true
                layer.textureSize: Qt.size(width * 2, height * 2)
                radius: Theme.radius
                color: Theme.panel
                border.color: Theme.line
                Glyph { x: 16; anchors.verticalCenter: parent.verticalCenter; code: Math.max(root.code, 32) }
                Level { x: 48; width: 164; anchors.verticalCenter: parent.verticalCenter; value: root.value }
                Label { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } text: Math.round(root.value * 100) + "%"; font.pixelSize: 12 }
            }
        }
    }
}
