import QtQuick
import qs.core

// NieR's paper over a surface: the fine grid and, with "rules", a double rule along the top and two small squares
// at the lower corners. It only draws in that look.
Item {
    id: root

    property bool rules: true
    anchors.fill: parent
    visible: Theme.nier

    Image {
        anchors.fill: parent
        fillMode: Image.Tile
        horizontalAlignment: Image.AlignLeft
        verticalAlignment: Image.AlignTop
        source: !Theme.nier ? "" : "data:image/svg+xml;utf8," + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="4" height="4">'
            + '<path d="M0 3.5H4M3.5 0V4" fill="none" stroke="' + Theme.ink + '" stroke-opacity="0.07"/></svg>')
    }
    Rectangle { visible: root.rules; x: 5; y: 3; width: parent.width - 10; height: 2; color: Theme.alpha(Theme.ink, 0.6) }
    Rectangle { visible: root.rules; x: 5; y: 7; width: parent.width - 10; height: 1; color: Theme.alpha(Theme.ink, 0.35) }
    Repeater {
        model: root.rules ? 2 : 0
        Rectangle {
            required property int index
            x: index ? root.width - 9 : 5
            y: root.height - 7
            width: 4; height: 3
            color: Theme.alpha(Theme.ink, 0.55)
        }
    }
}
