import QtQuick
import qs.core
import qs.widgets

Card {
    id: card
    // Slim: no bars, tighter.
    padding: slim ? 10 : 16
    readonly property bool watching: visible && !bar.compact
    onWatchingChanged: System.watching += watching ? 1 : -1
    Component.onCompleted: if (watching) System.watching += 1
    readonly property bool second: System.nvidia !== null && !System.nvidiaAlone
    // A graphics card with a power reading of its own is named like the processor; built-in graphics goes under CPU.
    readonly property bool ownGraphics: System.stats.gpuWatts !== undefined
    fullNeeds: 208 + (ownGraphics ? 22 : 0) + (second ? 78 : 0)
    slimNeeds: 134 + (ownGraphics ? 22 : 0) + (second ? 58 : 0)

    readonly property string memoryIcon: "M3 7h18a1 1 0 0 1 1 1v8h-20v-8a1 1 0 0 1 1 -1z M7 10v3 M12 10v3 M17 10v3 M5 16v2 M9.5 16v2 M14.5 16v2 M19 16v2"
    readonly property string graphicsIcon: "M3 4v16 M3 7h17a1 1 0 0 1 1 1v8a1 1 0 0 1 -1 1h-17 M12 12a3 3 0 1 0 6 0a3 3 0 1 0 -6 0 M7 10.5v3 M7 17v2.5 M11 17v2.5"

    component Gauge: Column {
        id: gauge
        property int code: 0
        property string drawn: ""
        property color tint: Theme.ink
        property var value: undefined
        property string unit: "%"
        spacing: card.slim ? 0 : 6
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 6
            Glyph { anchors.verticalCenter: parent.verticalCenter; visible: gauge.code > 0; code: Math.max(gauge.code, 32); size: 19; color: gauge.tint }
            Drawn { anchors.verticalCenter: parent.verticalCenter; visible: gauge.drawn !== ""; path: gauge.drawn; size: 20; color: gauge.tint }
            Label { anchors.verticalCenter: parent.verticalCenter; text: gauge.value === undefined ? "-" : Math.round(gauge.value) + gauge.unit; font.pixelSize: 18 }
        }
        Level { visible: !card.slim; width: parent.width; value: (gauge.value ?? 0) / 100; fill: (gauge.value ?? 0) >= 85 ? Theme.error : Theme.primary }
    }
    // One processor: how busy and how warm. `power` is what it draws, while it is busy, for the line above it.
    component Pair: Item {
        id: pair
        property int code: 0
        property string drawn: ""
        property color tint: Theme.ink
        property var load: undefined
        property var heat: undefined
        property var watts: undefined
        // From half load, and down to 40 %, so that it does not flicker at the edge.
        property bool busy: false
        onLoadChanged: busy = load >= (busy ? 40 : 50)
        readonly property string power: busy && watts !== undefined ? Math.round(watts) + " W" : ""
        implicitHeight: both.height
        Row {
            id: both
            spacing: 12
            Gauge { width: (pair.width - 12) / 2; code: pair.code; drawn: pair.drawn; tint: pair.tint; value: pair.load }
            Gauge { width: (pair.width - 12) / 2; code: 0xEB38; value: pair.heat; unit: "°C" }
        }
    }
    Column {
        x: card.padding
        width: parent.width - 2 * card.padding
        spacing: card.slim ? 8 : 14
        Gauge { width: parent.width; drawn: card.memoryIcon; value: System.stats.ram }
        Column {
            width: parent.width
            spacing: 6
            Tag { width: parent.width; text: processor.power ? "CPU · " + processor.power : "CPU" }
            Pair { id: processor; width: parent.width; code: 0xEF8E; load: System.stats.cpu; heat: System.stats.cpuTemp; watts: System.stats.cpuWatts }
        }
        Column {
            width: parent.width
            spacing: 6
            Tag { width: parent.width; visible: card.ownGraphics; text: graphics.power ? "GPU · " + graphics.power : "GPU" }
            Pair { id: graphics; width: parent.width; drawn: card.graphicsIcon; load: System.stats.gpu; heat: System.stats.gpuTemp; watts: System.stats.gpuWatts }
        }
        // The second card, while something uses it.
        Column {
            width: parent.width
            spacing: 6
            visible: card.second
            Tag { width: parent.width; text: other.power ? "NVIDIA · " + other.power : "NVIDIA"; ink: Theme.tertiary }
            Pair { id: other; width: parent.width; drawn: card.graphicsIcon; tint: Theme.tertiary; load: System.nvidia?.usage; heat: System.nvidia?.temp; watts: System.nvidia?.watts }
        }
    }
}
