import QtQuick
import qs.core

// A button with an icon, a label or both. Ghost unless prominent, outline or danger.
Rectangle {
    id: root

    property int code: 0
    property string label: ""
    property bool prominent: false
    property bool outline: false
    property bool danger: false
    // In a row or bar that NieR turns over (see Entry), the button stands on ink.
    readonly property bool onInk: parent?.inverted === true || parent?.parent?.inverted === true
    property color tint: onInk ? Theme.turnInk : Theme.ink
    readonly property bool turned: Theme.turns && mouse.containsMouse && !prominent && !danger // pointed: the other way round
    readonly property color content: prominent ? (onInk ? Theme.turnFill : Theme.primaryInk) : danger ? Theme.surface
        : turned ? (onInk ? Theme.turnFill : Theme.turnInk) : tint
    signal clicked

    width: label ? Math.ceil(inner.implicitWidth) + 20 : 28
    height: 28
    radius: Theme.round(Theme.dotted ? height / 2 : 9)
    color: prominent ? (onInk ? Theme.turnInk : Theme.primary) : danger ? Theme.error
        : turned ? (onInk ? Theme.turnInk : Theme.turnFill) : (mouse.containsMouse ? Theme.soft : "transparent")
    border.width: outline ? (Theme.phantom ? 2 : 1) : 0
    border.color: Theme.alpha(tint, Theme.own ? 0.5 : 0.22)
    rotation: Theme.phantom && (turned || prominent) ? -4 : 0 // Phantom's buttons jump when pointed at
    Behavior on rotation { NumberAnimation { duration: 160; easing.type: Easing.OutBack; easing.overshoot: 3 } }
    opacity: enabled ? 1 : 0.4

    Row {
        id: inner
        anchors.centerIn: parent
        spacing: 5
        Glyph { anchors.verticalCenter: parent.verticalCenter; visible: root.code > 0; code: Math.max(root.code, 32); size: root.label ? 13 : 15; color: root.content }
        Label { anchors.verticalCenter: parent.verticalCenter; visible: root.label !== ""; text: root.label; font.pixelSize: 12; color: root.content }
    }
    MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.clicked() }
}
