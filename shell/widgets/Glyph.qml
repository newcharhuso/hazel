import QtQuick
import qs.core

// A Tabler icon by code point.
Text {
    required property int code
    property int size: 17
    text: String.fromCodePoint(code)
    color: Theme.ink
    font.family: Theme.icons
    font.pixelSize: size
    horizontalAlignment: Text.AlignHCenter
    verticalAlignment: Text.AlignVCenter
    renderType: Text.CurveRendering
}
