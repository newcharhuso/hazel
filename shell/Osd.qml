import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import qs.core
import qs.widgets

// A short-lived bar at the bottom of the screen when the volume, the backlight or the sound device changes.
Scope {
    id: root

    property int code: 0
    property real value: 0
    property bool showing: false
    property bool armed: false // the first readings are not changes
    property string device: "" // set while the popup names a new output instead of showing a bar
    property string output: ""  // the output whose changes are being shown
    readonly property var sink: Pipewire.defaultAudioSink

    PwObjectTracker { objects: [root.sink] }
    VolumeStop { id: stop; on: Config.values.volumeStop !== false }
    function arm() {
        // A new output reads 0% until PipeWire has told about it.
        if (!sink?.ready || !sink.audio) { settle.restart(); return; }
        const changed = output !== "" && output !== sink.name;
        output = sink.name;
        armed = true;
        stop.last = sink.audio.volume;
        if (changed) show(sink.audio.muted ? 0xF1C3 : 0xEB51, sink.audio.volume, sink.nickname || sink.description || sink.name);
    }
    Timer { interval: 1500; running: true; onTriggered: root.arm() }
    Timer { id: hide; interval: root.device ? 2200 : 1400; onTriggered: root.showing = false }
    function show(icon, level, name) {
        if (!armed || Config.values.osd === false) return;
        code = icon;
        value = level;
        device = name ?? "";
        showing = true;
        hide.restart();
    }
    function volume() {
        // while the output is changing, readings belong to neither the old one nor the new one
        if (sink?.ready && sink.name === output && sink.audio) show(sink.audio.muted ? 0xF1C3 : 0xEB51, sink.audio.volume);
    }
    onSinkChanged: { armed = false; stop.last = -1; settle.restart(); }
    Timer { id: settle; interval: 600; onTriggered: root.arm() }
    Connections {
        target: root.sink?.audio ?? null
        function onVolumeChanged() { if (!(root.armed && stop.holds(root.sink.audio))) root.volume(); }
        function onMutedChanged() { root.volume(); }
    }

    // The first reading is not a change.
    Connections {
        target: Displays
        function onBacklightValueChanged() { if (Displays.backlightRead) root.show(0xEB7E, Displays.backlightValue); }
    }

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
                color: Theme.phantom ? "transparent" : Theme.panel
                border.color: Theme.phantom ? "transparent" : Theme.line
                NierPaper { rules: false }
                Slab { lean: 4; drop: 5; dots: false; fill: Theme.panel }
                Glyph { x: 16; anchors.verticalCenter: parent.verticalCenter; code: Math.max(root.code, 32) }
                Level { x: 48; width: 164; anchors.verticalCenter: parent.verticalCenter; value: root.value; visible: !root.device }
                Label { x: 48; width: 172; anchors.verticalCenter: parent.verticalCenter; text: root.device; font.pixelSize: 12; visible: root.device !== "" }
                Label { anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } text: Math.round(root.value * 100) + "%"; font.pixelSize: 12 }
            }
        }
    }
}
