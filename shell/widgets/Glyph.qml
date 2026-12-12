import QtQuick
import qs.core
import "../MaterialIcons.js" as Material

// A Tabler icon by code point. With "solidIcons" (on in the Nothing look), the Material (Rounded) icon that stands
// in for it where there is one (see MaterialIcons.js), like Nothing's own Quick Settings.
Text {
    required property int code
    property int size: 17
    readonly property int solid: Theme.solidIcons && Theme.materialIcons !== "" ? Material.of(code) : 0
    text: String.fromCodePoint(solid || code)
    color: Theme.ink
    font.family: solid ? Theme.materialIcons : Theme.icons
    font.pixelSize: solid ? Math.round(size * 1.15) : size
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    renderType: Text.QtRendering
}
