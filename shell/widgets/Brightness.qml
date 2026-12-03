import QtQuick
import qs.core

// Brightness for every monitor, or for all of them at once.
Column {
    id: root

    required property var bar
    readonly property bool several: Displays.names.length > 1
    width: parent ? parent.width : 0
    spacing: 4

    Component.onCompleted: { Displays.watching++; Displays.look(); }
    Component.onDestruction: Displays.watching--

    component Caption: Label { width: root.width; font.pixelSize: 11; color: Theme.faded }

    Caption { topPadding: 6; text: "Brightness" }
    Repeater {
        model: Store.syncBrightness ? [""] : Displays.names
        Column {
            id: shine
            required property string modelData
            readonly property string name: modelData || root.bar.output
            width: root.width
            Caption {
                visible: root.several
                text: !shine.modelData ? "All screens"
                    : Displays.title(shine.name) + (Displays.method(shine.name) === "software" ? " · dimmed in software" : "")
                color: Theme.ink
            }
            Slide {
                code: 0xEB30
                value: Displays.level(shine.name)
                onMoved: v => Displays.setLevel(shine.name, v)
            }
        }
    }
    Switch {
        visible: root.several
        title: "Same brightness on all screens"
        on: Store.syncBrightness
        onClicked: Displays.syncBrightness(!Store.syncBrightness, root.bar.output)
    }

    Caption {
        visible: text !== ""
        wrapMode: Text.Wrap
        color: Theme.error
        text: Displays.error.startsWith("Night light") ? "" : Displays.error
    }
}
