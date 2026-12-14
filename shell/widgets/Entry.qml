import QtQuick
import qs.core

// A row in a menu.
Rectangle {
    id: root

    property int code: 0
    property string icon: ""
    property string title: ""
    property string detail: ""
    property bool selected: false
    property bool clickable: true // false: only its buttons do anything
    property color mark: "transparent" // a coloured edge, to tell kinds of rows apart
    default property alias actions: trailing.data
    signal clicked
    signal rightClicked

    // NieR's menus turn the chosen or pointed row over, paper on ink; Phantom's put a red slash under it. What
    // stands in the row asks these.
    readonly property bool inverted: Theme.turns && (selected || (clickable && over.hovered))
    readonly property color ink: inverted ? Theme.turnInk : Theme.ink
    readonly property color quiet: inverted ? Theme.alpha(Theme.turnInk, 0.82) : Theme.faded
    readonly property bool bare: Theme.own && code === 0 && icon === "" // a small square (a star) stands for the icon
    // Phantom's rows do not line up: each stands in a little by its title, as the game's menus are set.
    readonly property int stagger: {
        if (!Theme.phantom) return 0;
        let sum = 0;
        for (let i = 0; i < title.length; i++) sum += title.charCodeAt(i);
        return (sum % 3) * 4;
    }

    width: parent ? parent.width : 0
    height: detail ? 48 : 38
    radius: Theme.round(10)
    color: Theme.phantom ? "transparent" : inverted && !Theme.nier ? Theme.ink : Theme.alpha(Theme.ink, selected ? 0.16 : (mouse.containsMouse ? 0.11 : 0.06))
    border.width: Theme.own ? 0 : 1
    border.color: Theme.alpha(Theme.ink, selected ? 0.3 : 0.08)

    HoverHandler { id: over }
    // Rows of a menu that has just opened come in one after another: Phantom's slide in from the left, NieR's unfold
    // from a thin line. Rows made later (a list refreshing) stay put. Only place and shape move: a row's opacity may
    // be its own (Settings dims hidden cards).
    property int order: 0
    transform: [Translate { id: slide }, Scale { id: unfold; origin.y: root.height / 2 }]
    SequentialAnimation {
        id: arrive
        PauseAnimation { duration: root.order * (Theme.nier ? 40 : 32) }
        ParallelAnimation {
            NumberAnimation { target: slide; property: "x"; to: 0; duration: 220; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
            NumberAnimation { target: unfold; property: "yScale"; to: 1; duration: 150; easing.type: Easing.OutCubic }
        }
    }
    Component.onCompleted: {
        if (!(Theme.phantom || Theme.nier) || Date.now() - Theme.openedAt > 600) return;
        const kids = parent ? parent.children : [];
        for (let i = 0; i < kids.length; i++) if (kids[i] === root) { order = Math.min(i, 12); break; }
        if (Theme.phantom) slide.x = -root.width - 20; // out of sight past the menu's left edge
        else unfold.yScale = 0.04;
        arrive.start();
    }
    // NieR: the ink wipes across a turned row from the left, with the thin lines that stand off it, and a small
    // square bobs at its left end, as the game's cursor (a menu clips what stands outside its rows).
    Rectangle {
        visible: Theme.nier && width > 0
        width: root.inverted ? parent.width : 0; height: parent.height
        color: Theme.ink
        Behavior on width { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
        Rectangle { y: -3; width: parent.width; height: 1; color: Theme.ink }
        Rectangle { y: parent.height + 2; width: parent.width; height: 1; color: Theme.ink }
    }
    Rectangle {
        id: cursor
        visible: Theme.nier && root.inverted && root.clickable
        x: 1; anchors.verticalCenter: parent.verticalCenter
        width: 5; height: 5
        color: Theme.surface
        SequentialAnimation on x {
            running: cursor.visible
            loops: Animation.Infinite
            NumberAnimation { to: 3; duration: 380; easing.type: Easing.InOutSine }
            NumberAnimation { to: 1; duration: 380; easing.type: Easing.InOutSine }
        }
    }
    // Phantom: a resting row is underlined; a turned one lies on a red slash with a white shadow.
    Rectangle { visible: Theme.phantom && !root.inverted; x: 8 + root.stagger; y: parent.height - 2; width: parent.width - 16 - root.stagger; height: 1; rotation: -0.6; color: Theme.line }
    // The slash snaps out from the left, in three layers: white, black, then red.
    Loader {
        active: Theme.phantom && root.inverted
        x: -6; y: -4; width: parent.width + 12; height: parent.height + 8
        sourceComponent: Canvas {
            transform: Scale { id: grow; xScale: 0.15 }
            NumberAnimation { running: true; target: grow; property: "xScale"; to: 1; duration: 130; easing.type: Easing.OutBack }
            onPaint: {
                const c = getContext("2d"), w = width - 6, h = height - 5, red = Theme.primary;
                const slash = (dx, dy) => { c.beginPath(); c.moveTo(8 + dx, 4 + dy); c.lineTo(w + dx, dy); c.lineTo(w - 9 + dx, h - 3 + dy); c.lineTo(dx, h + dy); c.closePath(); };
                slash(5, 4); c.fillStyle = "white"; c.fill();
                slash(2, 1); c.fillStyle = "black"; c.fill();
                slash(0, 0); c.fillStyle = "rgb(" + Math.round(red.r * 255) + "," + Math.round(red.g * 255) + "," + Math.round(red.b * 255) + ")"; c.fill();
            }
        }
    }
    // Its icons stand on a tilted plate, white at rest and black on the slash.
    Rectangle {
        visible: Theme.phantom && root.code > 0
        x: 7 + root.stagger; anchors.verticalCenter: parent.verticalCenter
        width: 23; height: 23
        rotation: root.inverted ? -12 : -5
        color: root.inverted ? Theme.surface : Theme.ink
        border.width: root.inverted ? 2 : 0; border.color: Theme.ink
        Behavior on rotation { NumberAnimation { duration: 110; easing.type: Easing.OutBack } }
    }
    Star { visible: root.bare && Theme.phantom; x: 9 + root.stagger; rotation: root.inverted ? -15 : 0; anchors.verticalCenter: parent.verticalCenter; width: 14; height: 14; color: root.inverted ? Theme.turnInk : Theme.primary }
    Rectangle { visible: root.bare && Theme.nier; x: 11; anchors.verticalCenter: parent.verticalCenter; width: 9; height: 9; color: root.ink }
    Rectangle { visible: root.mark.a > 0; x: 4; anchors.verticalCenter: parent.verticalCenter; width: 3; height: parent.height - 16; radius: Theme.round(1.5); color: root.inverted ? Theme.surface : root.mark }
    MouseArea { id: mouse; anchors.fill: parent; enabled: root.clickable; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: event => event.button === Qt.RightButton ? root.rightClicked() : root.clicked() }
    Glyph {
        id: glyph; x: 10 + root.stagger; anchors.verticalCenter: parent.verticalCenter; visible: root.code > 0; code: Math.max(root.code, 32)
        size: Theme.phantom ? 14 : 16; color: Theme.phantom ? (root.inverted ? Theme.ink : Theme.surface) : root.ink
        rotation: Theme.phantom ? (root.inverted ? -12 : -5) : 0
    }
    Image { x: 9; anchors.verticalCenter: parent.verticalCenter; width: 20; height: 20; sourceSize: Qt.size(40, 40); source: root.icon; visible: root.icon !== "" }
    Column {
        x: (root.code > 0 || root.icon !== "" ? 38 : root.bare ? 28 : 11) + root.stagger
        width: parent.width - x - trailing.width - 16
        anchors.verticalCenter: parent.verticalCenter
        spacing: 1
        // Phantom: the chosen row's words jump out, a little larger and tilted.
        transformOrigin: Item.Left
        scale: Theme.phantom && root.inverted ? 1.08 : 1
        rotation: Theme.phantom && root.inverted ? -2.5 : 0
        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutBack } }
        Label { width: parent.width; text: root.title; font.pixelSize: Theme.phantom ? 13 : 12; font.family: Theme.phantom ? Theme.display : Theme.font; color: root.ink }
        Label { width: parent.width; visible: root.detail !== ""; text: root.detail; font.pixelSize: 10; color: root.quiet }
    }
    Row { id: trailing; anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } spacing: 2 }
}
