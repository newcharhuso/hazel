import QtQuick
import qs.core

// The frame of a menu: a title with its buttons, then a column that scrolls once the screen is too short.
Item {
    id: root

    required property var bar
    property string title: ""
    property int titleCode: 0
    property int menuWidth: 340
    property alias tools: toolRow.data
    property alias view: flick
    property var back: null // set where this menu stands inside another: what its arrow does
    default property alias content: column.data
    readonly property int head: title ? (Theme.nier ? 46 : Theme.phantom ? 44 : 38) : 0
    implicitHeight: head + column.implicitHeight
    focus: true
    Keys.onEscapePressed: back ? back() : bar.close()

    IconButton { id: arrow; x: -6; visible: root.back !== null; code: 0xEA60; onClicked: root.back() }
    Glyph { id: mark; x: arrow.visible ? 26 : 0; y: 5; visible: root.titleCode > 0; code: Math.max(root.titleCode, 32); size: 18; color: Theme.primary }
    // NieR's heading: a square, the title in spaced capitals, and a heavy and a light rule under it.
    Rectangle { visible: Theme.nier && root.title !== "" && !mark.visible; x: arrow.visible ? 28 : 2; y: 9; width: 10; height: 10; color: Theme.ink }
    // Phantom's: the title cut out letter by letter.
    Ransom {
        visible: Theme.phantom && root.title !== ""
        x: (arrow.visible ? 26 : 0) + (mark.visible ? 26 : 0) + 2; y: 0
        text: root.title; size: 17; maxWidth: parent.width - toolRow.width - 12 - x
    }
    // NieR's title types itself out behind a block cursor, which stays and blinks; its rules draw in from the left
    // meanwhile.
    property real typed: 0
    readonly property bool typing: Theme.nier && typed < title.length
    SequentialAnimation {
        id: typer
        NumberAnimation { target: root; property: "typed"; from: 0; to: root.title.length; duration: Math.min(30 * root.title.length, 420) }
    }
    Component.onCompleted: if (Theme.nier && Date.now() - Theme.openedAt < 600) typer.start(); else typed = title.length
    onTitleChanged: if (!typer.running) typed = title.length
    Label {
        visible: !Theme.phantom
        y: 4; x: (arrow.visible ? 26 : 0) + (mark.visible ? 26 : Theme.nier ? 20 : 0); width: parent.width - toolRow.width - 8 - x
        text: Theme.nier ? root.title.slice(0, Math.round(root.typed)) : root.title
        font.family: Theme.display; font.pixelSize: Theme.dotted ? 18 : Theme.nier ? 16 : 15; font.bold: Theme.dotted || root.titleCode > 0
        font.capitalization: Theme.nier ? Font.AllUppercase : Font.MixedCase; font.letterSpacing: Theme.nier ? 2.5 : 0
        Rectangle {
            id: blink
            property bool lit: true
            visible: Theme.nier && lit && root.title !== ""
            x: parent.contentWidth + 2; y: 3; width: 9; height: parent.height - 6
            color: Theme.ink
            // Lit while typing, then on and off at a terminal's pace.
            Timer { running: Theme.nier && !root.typing && root.visible; interval: 530; repeat: true; onTriggered: blink.lit = !blink.lit }
        }
    }
    Rectangle { visible: Theme.nier && root.title !== ""; y: 32; width: parent.width * Math.min(1, root.typed / Math.max(1, root.title.length) * 1.4); height: 3; color: Theme.alpha(Theme.ink, 0.75) }
    Rectangle { visible: Theme.nier && root.title !== ""; y: 38; width: parent.width * Math.min(1, root.typed / Math.max(1, root.title.length)); height: 1; color: Theme.alpha(Theme.ink, 0.4) }
    Row { id: toolRow; anchors.right: parent.right; spacing: 2; height: 28 }
    Flickable {
        id: flick
        y: root.head
        width: parent.width
        height: Math.max(0, parent.height - y)
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        Column { id: column; width: flick.width; spacing: 6 }
    }
}
