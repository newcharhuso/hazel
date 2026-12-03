import QtQuick
import qs.core

// One card of the sidebar. While a menu grows out of it, the menu's shape paints its surface instead.
Item {
    id: root

    required property var bar
    property int padding: 8
    property bool hosted: bar.menuCard === root
    default property alias content: body.data
    width: parent ? parent.width : 0
    implicitHeight: body.childrenRect.height + 2 * padding

    Rectangle {
        anchors.fill: parent
        radius: Theme.radius
        color: Theme.card
        border.color: Theme.line
        border.width: 1
        visible: !root.hosted
    }
    Item {
        id: body
        x: 0
        y: root.padding
        width: root.width
        height: childrenRect.height
    }
}
