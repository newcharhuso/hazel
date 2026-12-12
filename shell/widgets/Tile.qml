import QtQuick
import qs.core

// An icon button. `tip` shows beside the bar while pointed at.
Rectangle {
    id: root

    required property var bar
    property int code: 0
    property string caption: ""
    property bool lit: false
    property bool slim: false // smaller, in a slim card
    property bool chosen: false
    // NieR turns a pointed tile over, paper on ink.
    readonly property bool inverted: Theme.turns && (lit || chosen || mouse.containsMouse)
    property color tint: lit || inverted ? Theme.primaryInk : Theme.ink
    property var tip: [] // title, then lines
    default property alias content: extra.data
    signal clicked
    signal rightClicked
    signal scrolled(int steps)

    // Nothing's look: round, bare until it is on or pointed at.
    width: slim ? 34 : 40
    height: slim ? (caption ? 36 : 30) : caption || Theme.dotted ? 40 : 34
    radius: Theme.round(Theme.dotted ? height / 2 : 11)
    rotation: Theme.phantom && inverted ? (lit ? -7 : 6) : 0 // Phantom tilts what is on or pointed at
    Behavior on rotation { NumberAnimation { duration: 170; easing.type: Easing.OutBack; easing.overshoot: 3 } }
    border.width: Theme.phantom && inverted ? 2 : 0
    border.color: Theme.ink
    color: lit || inverted ? Theme.primary : (mouse.containsMouse || chosen ? (Theme.dotted ? Theme.glass : Theme.soft) : "transparent")

    Column {
        anchors.centerIn: parent
        spacing: 1
        Glyph { visible: root.code > 0; anchors.horizontalCenter: parent.horizontalCenter; code: Math.max(root.code, 32); color: root.tint }
        Label { visible: root.caption !== ""; anchors.horizontalCenter: parent.horizontalCenter; text: root.caption; font.pixelSize: 9; color: root.inverted ? Theme.primaryInk : Theme.faded }
    }
    Item { id: extra; anchors.fill: parent }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        property real wheel: 0
        onClicked: event => event.button === Qt.RightButton ? root.rightClicked() : root.clicked()
        onContainsMouseChanged: root.bar.hint(containsMouse ? root : null, root.tip)
        onWheel: event => {
            wheel += event.angleDelta.y;
            const steps = Math.trunc(wheel / 120);
            if (steps !== 0) { wheel -= steps * 120; root.scrolled(steps); }
        }
    }
}
