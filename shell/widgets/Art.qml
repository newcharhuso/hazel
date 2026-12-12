import QtQuick
import Quickshell.Widgets
import qs.core

// A player's artwork, or a note while there is none.
ClippingRectangle {
    id: root
    property var player: null
    property int size: 46
    width: size; height: size; radius: Theme.round(7)
    color: Theme.soft
    Image {
        id: cover
        anchors.fill: parent
        source: root.player?.trackArtUrl ?? ""
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(root.size * 2, root.size * 2)
        asynchronous: true
    }
    Glyph { anchors.centerIn: parent; visible: cover.status !== Image.Ready; code: 0xEAFC; size: root.size / 2 }
}
