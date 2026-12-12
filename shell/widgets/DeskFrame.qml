import QtQuick
import qs.core

// The frame of a desktop widget: moved by its title bar, resized at its right and bottom edges and any corner,
// within its parent.
Rectangle {
    id: root

    property string title: ""
    property string note: ""
    property real minWidth: 280
    property real minHeight: 160
    property alias tools: tools.data
    default property alias content: body.data
    signal placed(real x, real y, real w, real h) // after a move or resize
    signal closed

    readonly property int reach: 8 // how far outside the card its edges can still be taken hold of
    readonly property var grips: [right, bottom, topLeft, topRight, bottomLeft, bottomRight]
    readonly property bool busy: mover.pressed || grips.some(g => g.pressed)
    readonly property bool sizing: grips.some(g => g.pressed || g.containsMouse)

    // Puts it where it was left, pulled back inside if the screen has since become smaller.
    function place(px, py, w, h) {
        if (!parent || parent.width <= 0) return;
        width = Math.round(Math.max(minWidth, Math.min(w, parent.width)));
        height = Math.round(Math.max(minHeight, Math.min(h, parent.height)));
        x = Math.round(Math.max(0, Math.min(px, parent.width - width)));
        y = Math.round(Math.max(0, Math.min(py, parent.height - height)));
    }

    radius: Theme.round(Theme.dotted ? Theme.radius : 14) // the Nothing look rounds them like the cards
    color: Theme.phantom ? "transparent" : Theme.card // as see-through as the sidebar's cards
    border.width: Theme.phantom ? 0 : 1
    border.color: sizing ? Theme.alpha(Theme.primary, 0.8) : Theme.line

    Rectangle { visible: Theme.nier; x: 4; y: 4; width: parent.width; height: parent.height; z: -1; color: "#38000000" }
    DotGrid { rounding: root.radius; visible: Config.values.dotGrid === true && !Theme.own }
    NierPaper { rules: false }
    Slab { lean: 4 }
    Item {
        id: bar
        width: parent.width; height: 36
        // NieR's windows are headed by a strip of ink, Phantom's by a red slash.
        Rectangle { visible: Theme.turns; anchors.fill: parent; anchors.margins: Theme.phantom ? 5 : 0; color: Theme.turnFill
            transform: Matrix4x4 { matrix: Theme.phantom ? Qt.matrix4x4(1, -0.15, 0, 3, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) : Qt.matrix4x4() } }
        MouseArea {
            id: mover
            anchors.fill: parent
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            drag.target: root
            drag.threshold: 3
            drag.minimumX: 0; drag.minimumY: 0
            drag.maximumX: root.parent ? root.parent.width - root.width : 0
            drag.maximumY: root.parent ? root.parent.height - root.height : 0
            onReleased: root.placed(Math.round(root.x), Math.round(root.y), root.width, root.height)
        }
        Row {
            x: 14; width: parent.width - x - tools.width - 52
            anchors.verticalCenter: parent.verticalCenter
            spacing: 8
            clip: true
            Label { id: name; width: Math.min(implicitWidth, parent.width); text: root.title; font.pixelSize: 12; font.bold: true; color: Theme.turns ? Theme.turnInk : Theme.ink }
            Label { anchors.baseline: name.baseline; text: root.note; font.pixelSize: 10; color: Theme.turns ? Theme.alpha(Theme.turnInk, 0.8) : Theme.faded; visible: parent.width - name.width - 8 >= implicitWidth }
        }
        Row {
            readonly property bool inverted: Theme.turns // its buttons stand on the strip
            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
            spacing: 2
            Row { id: tools; spacing: 2 }
            IconButton { code: 0xEB55; onClicked: root.closed() }
        }
    }
    Item {
        id: body
        anchors { fill: parent; topMargin: bar.height; leftMargin: 8; rightMargin: 8; bottomMargin: 10 }
        clip: true
    }

    component Grip: MouseArea {
        property int across: 0 // which side moves: -1 left, 1 right, 0 neither
        property int down: 0 // -1 top, 1 bottom
        property point from
        property rect was
        cursorShape: across && down ? (across === down ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor) : across ? Qt.SizeHorCursor : Qt.SizeVerCursor
        preventStealing: true
        hoverEnabled: true
        onPressed: mouse => { from = mapToItem(root.parent, mouse.x, mouse.y); was = Qt.rect(root.x, root.y, root.width, root.height); }
        onPositionChanged: mouse => {
            if (!pressed) return; // hovering reports movement too
            const now = mapToItem(root.parent, mouse.x, mouse.y);
            const limit = (value, least, most) => Math.round(Math.max(least, Math.min(value, most)));
            // The opposite side stays where it is.
            if (across > 0) root.width = limit(was.width + now.x - from.x, root.minWidth, root.parent.width - was.x);
            if (across < 0) { root.width = limit(was.width - now.x + from.x, root.minWidth, was.x + was.width); root.x = was.x + was.width - root.width; }
            if (down > 0) root.height = limit(was.height + now.y - from.y, root.minHeight, root.parent.height - was.y);
            if (down < 0) { root.height = limit(was.height - now.y + from.y, root.minHeight, was.y + was.height); root.y = was.y + was.height - root.height; }
        }
        onReleased: root.placed(root.x, root.y, root.width, root.height)
    }
    // A corner reaching `inside` the card, with two strokes to show it.
    component Corner: Grip {
        id: at
        property real inside: 12 // little at the top, where the buttons are
        width: inside + root.reach; height: width
        x: across < 0 ? -root.reach : root.width - inside
        y: down < 0 ? -root.reach : root.height - inside
        Repeater {
            model: [{ in: 8.5, long: 8 }, { in: 6.5, long: 3 }] // from the card's corner
            Rectangle {
                required property var modelData
                x: (at.across < 0 ? root.reach + modelData.in : at.inside - modelData.in) - width / 2
                y: (at.down < 0 ? root.reach + modelData.in : at.inside - modelData.in) - height / 2
                width: modelData.long; height: 1.5
                rotation: at.across === at.down ? -45 : 45
                color: Theme.alpha(Theme.ink, 0.45)
            }
        }
    }
    Grip { id: right; across: 1; width: 2 * root.reach; anchors { right: parent.right; rightMargin: -root.reach; top: parent.top; topMargin: bar.height; bottom: parent.bottom; bottomMargin: 22 } }
    Grip { id: bottom; down: 1; height: 2 * root.reach; anchors { bottom: parent.bottom; bottomMargin: -root.reach; left: parent.left; leftMargin: 14; right: parent.right; rightMargin: 22 } }
    Corner { id: topLeft; across: -1; down: -1 }
    Corner { id: topRight; across: 1; down: -1 }
    Corner { id: bottomLeft; across: -1; down: 1; inside: 14 }
    Corner { id: bottomRight; across: 1; down: 1; inside: 22 }
}
