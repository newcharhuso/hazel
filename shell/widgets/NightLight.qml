import QtQuick
import qs.core

// Night light for every monitor, or for all of them at once.
Column {
    id: root

    required property var bar
    readonly property bool several: Displays.names.length > 1
    readonly property real warmest: 2000
    readonly property real coolest: 6500
    width: parent ? parent.width : 0
    spacing: 4

    component Caption: Label { width: root.width; font.pixelSize: 11; color: Theme.faded }

    Caption { text: "Night light" }
    Repeater {
        model: Store.syncNight ? [""] : Displays.names
        Column {
            id: night
            required property string modelData
            readonly property string name: modelData || root.bar.output
            readonly property var now: Displays.night(name)
            width: root.width
            Caption {
                visible: root.several
                text: night.modelData ? Displays.title(night.name) : "All screens"
                color: Theme.ink
            }
            Slide {
                code: 0xEAF8
                lit: night.now.on
                fill: night.now.on ? Theme.secondary : Theme.alpha(Theme.ink, 0.35)
                // Further right is warmer.
                value: (root.coolest - night.now.temp) / (root.coolest - root.warmest)
                text: night.now.on ? night.now.temp + " K" : "Off"
                onTapped: Displays.setNight(night.name, { on: !night.now.on })
                onMoved: v => Displays.setNight(night.name, { on: true, temp: Math.round((root.coolest - v * (root.coolest - root.warmest)) / 100) * 100 })
            }
        }
    }
    Switch {
        visible: root.several
        title: "Same night light on all screens"
        on: Store.syncNight
        onClicked: Displays.syncNight(!Store.syncNight, root.bar.output)
    }
    Caption {
        visible: text !== ""
        wrapMode: Text.Wrap
        color: Theme.error
        text: Displays.refused.length ? "Could not change the colours of " + Displays.refused.map(n => Displays.title(n)).join(", ") + ". Either the screen does not allow it, or another night light program holds it."
            : Displays.error.startsWith("Night light") ? Displays.error : ""
    }
}
