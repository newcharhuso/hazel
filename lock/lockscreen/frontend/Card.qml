import QtQuick
import QtQuick.Effects

// Same surface as the Hazel sidebar cards, with the wallpaper blurred behind it (the compositor cannot do that
// on a lock surface, so the card blurs its own piece of the wallpaper).
Rectangle {
    id: card
    property var theme: null // the lock's Theme, which has the colours for the theme in use
    property Item backdrop: null // the wallpaper, to blur behind the card
    radius: theme ? theme.radius : 18
    color: theme ? theme.surface : Qt.rgba(28 / 255, 26 / 255, 12 / 255, 0.74)
    border.width: theme?.phantom ? 2 : 1
    border.color: theme ? theme.line : Qt.rgba(1, 247 / 255, 233 / 255, 0.14)

    // Blurred beyond the card's edge too, so the edges do not fade; the card's shape cuts it back.
    readonly property real bleed: 48
    property rect area: Qt.rect(-bleed, -bleed, width + 2 * bleed, height + 2 * bleed)
    function place() {
        if (!backdrop) return;
        const at = backdrop.mapFromItem(card, -bleed, -bleed);
        area = Qt.rect(at.x, at.y, width + 2 * bleed, height + 2 * bleed);
    }
    onXChanged: place()
    onYChanged: place()
    onWidthChanged: place()
    onHeightChanged: place()
    onBackdropChanged: place()
    Component.onCompleted: Qt.callLater(place)
    Connections { target: card.backdrop; function onWidthChanged() { card.place(); } function onHeightChanged() { card.place(); } }

    Item {
        id: blurred
        z: -1
        anchors.fill: parent
        visible: card.backdrop !== null && card.width > 0
        layer.enabled: visible
        layer.effect: MultiEffect { maskEnabled: true; maskSource: shape; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }
        ShaderEffectSource {
            id: piece
            x: -card.bleed; y: -card.bleed
            width: card.width + 2 * card.bleed; height: card.height + 2 * card.bleed
            sourceItem: card.backdrop
            sourceRect: card.area
            visible: false
        }
        MultiEffect {
            x: -card.bleed; y: -card.bleed
            width: piece.width; height: piece.height
            source: piece
            blurEnabled: true; blur: 1; blurMax: 48
        }
    }
    // Phantom's hard red shadow.
    Rectangle { z: -2; x: 6; y: 7; width: parent.width; height: parent.height; color: card.theme?.primary ?? "red"; visible: card.theme?.phantom === true }
    // NieR's paper, as on the sidebar: a fine grid and a double rule along the top.
    Item {
        anchors.fill: parent
        visible: card.theme?.nier === true
        Image {
            anchors.fill: parent
            fillMode: Image.Tile
            horizontalAlignment: Image.AlignLeft
            verticalAlignment: Image.AlignTop
            source: !parent.visible ? "" : "data:image/svg+xml;utf8," + encodeURIComponent('<svg xmlns="http://www.w3.org/2000/svg" width="4" height="4">'
                + '<path d="M0 3.5H4M3.5 0V4" fill="none" stroke="' + card.theme.ink + '" stroke-opacity="0.07"/></svg>')
        }
        Rectangle { x: 6; y: 5; width: parent.width - 12; height: 2; color: Qt.alpha(card.theme?.ink ?? "black", 0.6) }
        Rectangle { x: 6; y: 9; width: parent.width - 12; height: 1; color: Qt.alpha(card.theme?.ink ?? "black", 0.35) }
    }
    Item {
        id: shape
        anchors.fill: parent
        visible: false
        layer.enabled: true
        Rectangle { anchors.fill: parent; radius: card.radius }
    }
}
