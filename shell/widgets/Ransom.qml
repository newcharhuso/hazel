import QtQuick
import qs.core

// Phantom's headings: each letter cut out on a scrap of its own, white, black or red, tilted, and set in two
// faces by turns. Shrinks to `maxWidth` if it would run longer.
Item {
    id: root

    property string text: ""
    property int size: 18
    property real maxWidth: 1e6
    implicitWidth: letters.implicitWidth * scale
    implicitHeight: size * 1.4
    width: implicitWidth; height: implicitHeight
    scale: Math.min(1, maxWidth / Math.max(1, letters.implicitWidth))
    transformOrigin: Item.TopLeft

    Row {
        id: letters
        spacing: 1
        Repeater {
            model: root.text.toUpperCase().split("")
            Item {
                id: cut
                required property string modelData
                required property int index
                readonly property int code: modelData.charCodeAt(0)
                readonly property int kind: (code * 7 + index * 3) % 5 // 0 and 3 white, 1 and 4 black, 2 red
                readonly property bool blank: modelData.trim() === ""
                width: blank ? root.size * 0.45 : scrap.width
                height: root.size * 1.4
                // Each letter drops into place after the one before, and bounces.
                opacity: 0
                transform: Translate { id: fall; y: -root.size }
                Component.onCompleted: land.start()
                SequentialAnimation {
                    id: land
                    PauseAnimation { duration: cut.index * 38 }
                    ParallelAnimation {
                        NumberAnimation { target: fall; property: "y"; to: 0; duration: 190; easing.type: Easing.OutBack; easing.overshoot: 2.6 }
                        NumberAnimation { target: cut; property: "opacity"; to: 1; duration: 70 }
                    }
                }
                Rectangle {
                    id: scrap
                    visible: !cut.blank
                    y: (cut.index % 2) * root.size * 0.12
                    width: letter.implicitWidth + root.size * 0.3
                    height: root.size * 1.22
                    rotation: [-7, 5, -3, 8, -5, 4, -8, 3][(cut.code + cut.index) % 8]
                    color: [Theme.ink, Theme.surface, Theme.primary, Theme.ink, Theme.surface][cut.kind]
                    border.width: cut.kind === 1 || cut.kind === 4 ? 2 : 0
                    border.color: Theme.ink
                    Text {
                        id: letter
                        anchors.centerIn: parent
                        text: cut.modelData
                        color: cut.kind === 0 || cut.kind === 3 ? Theme.surface : Theme.ink
                        font.family: (cut.code + cut.index) % 3 === 1 ? Theme.serif : Theme.display
                        font.pixelSize: root.size * ((cut.code + cut.index) % 4 === 0 ? 1.1 : 1)
                        renderType: Text.QtRendering
                    }
                }
            }
        }
    }
}
