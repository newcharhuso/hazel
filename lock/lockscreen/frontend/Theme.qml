import QtQuick

QtObject {
    readonly property color background: "#1a1409"
    // The password cells: the surface and edge of the cards, filled with the palette's colours.
    readonly property color surface: Qt.rgba(28 / 255, 26 / 255, 12 / 255, 0.74)
    readonly property color line: Qt.rgba(1, 247 / 255, 233 / 255, 0.14)
    readonly property color ink: "#fff7e9"
    readonly property color primary: "#efe4cc"
    readonly property color primaryInk: "#2c271b"
    readonly property color orange: "#ff9f67"
    readonly property color orangeDot: "#2c1a0c"
    property color blink: "#cba6f7" // a power button chosen, and the cells asking for its password
    readonly property color error: "#f3798c"
    readonly property color success: "#cef058"
    readonly property color text: "white"

    readonly property string displayFont: "JetBrainsMono NF SemiBold"
    readonly property string uiFont: "JetBrainsMono NF SemiBold"
}
