pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// The touchpad's edges (edgepad.py): the left one for volume, the right one for brightness, the bottom one to pick a
// window, the top one to skip tracks; the pointer is held back meanwhile (edgepad.py). Off until "edgeGestures" is on. The sidebar's own popup shows the new volume and brightness.
Singleton {
    id: root

    readonly property bool enabled: Config.values.edgeGestures === true
    property string trouble: "" // why it is not working, for the settings page
    readonly property var sink: Pipewire.defaultAudioSink
    signal switchStarted
    signal switchMoved(int steps)
    signal switchEnded
    signal trackSkipped(bool forward)
    signal playbackToggled

    PwObjectTracker { objects: [root.sink] }

    function line(text) {
        const [what, value] = text.trim().split(" ");
        if (what === "volume" && sink?.ready && sink.audio) {
            sink.audio.volume = Math.max(0, Math.min(1, sink.audio.volume + Number(value)));
            if (sink.audio.muted) sink.audio.muted = false;
        } else if (what === "brightness") {
            const output = Compositor.monitors.find(m => m.focused)?.name ?? "";
            if (output) {
                Displays.setLevel(output, Math.max(0.02, Math.min(1, Displays.level(output) + Number(value))));
                Displays.nudged(Displays.level(output));
            }
        } else if (what === "mute" && sink?.ready && sink.audio) {
            sink.audio.muted = !sink.audio.muted;
        } else if (what === "track") {
            const player = Cover.player;
            if (!player) return;
            if (value === "toggle") {
                if (!player.canTogglePlaying) return;
                player.togglePlaying();
                playbackToggled();
                return;
            }
            if (value === "next" && player.canGoNext) player.next();
            else if (value !== "next" && player.canGoPrevious) player.previous();
            else return;
            trackSkipped(value === "next");
        } else if (what === "switch") {
            if (value === "start") switchStarted();
            else if (value === "end") switchEnded();
            else switchMoved(parseInt(value));
        }
    }

    Process {
        id: reader
        running: root.enabled
        command: ["/usr/bin/python3", "-I", Quickshell.shellDir + "/edgepad.py"]
        stdout: SplitParser { onRead: data => root.line(data) }
        stderr: StdioCollector { onStreamFinished: root.trouble = text.trim() }
        onStarted: root.trouble = ""
        // The touchpad can go away (a suspend) and come back; a refusal to read it is not tried again at once.
        onExited: code => { if (root.enabled) retry.start(); }
    }
    Timer { id: retry; interval: 10000; onTriggered: if (root.enabled) reader.running = true }
}
