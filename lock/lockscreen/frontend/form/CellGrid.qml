pragma ComponentBehavior: Bound
import QtQuick
import "GridState.js" as GridState
import "RevealLayout.js" as Layout

Item {
    id: root
    required property var controller
    property int exitStep: 0
    required property var theme
    property string visibilityPhase: "shown"
    property real elapsedMs: 0
    property var fadeRanks: Layout.ranks(21)
    readonly property int visibleCellCount: controller.visibleCellCount
    // A power button chosen: the cells blink in waves from the centre, asking for the password.
    property string armed: ""
    property real waveMs: -1 // how far the waves have run; -1: none
    readonly property int waveEvery: 800
    property int blinks: 2 // 0: only the button shows the choice
    function ripple() { if (armed && blinks > 0) waves.restart(); }
    function still() { waves.stop(); waveMs = -1; }
    onArmedChanged: armed ? ripple() : still()
    NumberAnimation {
        id: waves
        target: root; property: "waveMs"
        from: 0; to: root.waveEvery * root.blinks; duration: to
        onFinished: root.waveMs = -1
    }
    Connections {
        target: root.controller
        function onAnimationPhaseChanged() { if (root.controller.animationPhase === "authenticating") root.still(); }
        function onErrorAnimationFinished() { root.ripple(); } // a wrong password leaves the choice made
    }
    width: 400; height: 400
    Repeater {
        id: cells
        model: 21
        delegate: Item {
            id: slot
            required property int index
            objectName: "radialCell" + index
            property bool available: index < root.visibleCellCount
            property real appearOpacity: index < 13 ? 1 : 0
            property int appearDelayMs: 0
            readonly property var visual: root.controller.cellVisual(index, root.exitStep)
            readonly property bool appearDot: index >= 13 && appearAnimation.running
                && root.controller.animationState.inputLength <= index
            x: GridState.CELL_POSITIONS[index][0]; y: GridState.CELL_POSITIONS[index][1]
            // steps from the centre cell
            readonly property int ring: (Math.abs(x - 160) + Math.abs(y - 160)) / 80
            readonly property real glow: {
                if (root.waveMs < 0) return 0;
                const t = root.waveMs % root.waveEvery - ring * 120;
                return t > 0 && t < 280 ? 0.85 * Math.sin(Math.PI * t / 280) : 0;
            }
            width: 80; height: 80
            opacity: {
                if (!available || visual.mode === "hidden") return 0;
                let alpha = appearOpacity;
                const ramp = Layout.progress(root.elapsedMs, root.fadeRanks[index] * 4, 120);
                if (root.visibilityPhase === "out") alpha *= 1 - ramp;
                else if (root.visibilityPhase === "in") alpha *= ramp;
                else if (root.visibilityPhase === "hidden") alpha = 0;
                return alpha;
            }
            function updateAppearance() {
                appearAnimation.stop();
                // Start the exit transition with all available cells fully visible.
                if (index < 13 || root.exitStep > 0) { appearOpacity = 1; return; }
                appearOpacity = 0;
                if (available) {
                    appearDelayMs = root.fadeRanks[index] * 5;
                    appearAnimation.restart();
                }
            }
            onAvailableChanged: updateAppearance()
            Component.onCompleted: updateAppearance()
            SequentialAnimation {
                id: appearAnimation
                PauseAnimation { duration: slot.appearDelayMs }
                NumberAnimation { target: slot; property: "appearOpacity"; to: 1; duration: 120 }
                PauseAnimation { duration: 230 }
            }
            Cell {
                anchors.fill: parent
                theme: root.theme
                visual: slot.appearDot ? { mode: "idleDot", shape: -1 } : slot.visual
            }
            Tile { visible: slot.glow > 0; color: root.theme.blink; opacity: slot.glow }
        }
    }
}
