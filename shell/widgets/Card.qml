import QtQuick
import qs.core

// One card of the sidebar. While a menu grows out of it, the menu's shape paints its surface instead.
Item {
    id: root

    required property var bar
    property int padding: 8
    // The slim version: the sidebar sets it on a card when the screen is short (see Bar's `fit`) or when the user
    // forces it. A card says how tall it is either way, for that reckoning.
    property bool slim: false
    property real fullNeeds: 0
    property real slimNeeds: 0
    readonly property real needs: slim ? slimNeeds : fullNeeds
    property bool hosted: bar.menuCard === root
    default property alias content: body.data
    width: parent ? parent.width : 0
    implicitHeight: body.childrenRect.height + 2 * padding

    // NieR's panels throw a hard shadow.
    Rectangle { x: 3; y: 3; width: parent.width; height: parent.height; color: "#38000000"; visible: Theme.nier && !root.hosted }
    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: Theme.card
        border.color: Theme.line
        border.width: 1
        visible: !root.hosted && !Theme.phantom
    }
    Slab { visible: Theme.phantom && !root.hosted }
    DotGrid { visible: Config.values.dotGrid === true && !Theme.own && !root.hosted }
    NierPaper { visible: Theme.nier && !root.hosted }
    Item {
        id: body
        x: 0
        y: root.padding
        width: root.width
        height: childrenRect.height
    }
}
