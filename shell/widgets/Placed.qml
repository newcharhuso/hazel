import QtQuick
import qs.core

// Gives one card of the sidebar its place. The card stays here whatever the arrangement says; only the place
// moves.
Item {
    required property string name
    required property var stacks // the bar's reckoning of where each group is
    readonly property string group: stacks.groupOf(name)
    // The height it takes in its group: nothing while it or its card is not shown.
    readonly property real takes: visible && children.length && children[0].visible ? children[0].height : 0
    x: stacks.left
    y: stacks.start(group) + stacks.above(group, name)
    width: stacks.width
    height: takes
    visible: !Arrangement.hidden(name) && stacks.shows(group)
}
