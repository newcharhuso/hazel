import QtQuick
import qs.core
import qs.widgets

// This monitor's workspaces: the shown one is a long pill, ones with windows are brighter dots.
Card {
    id: card
    readonly property var list: Compositor.spaces(bar.output)
    padding: slim ? 3 : 6
    fullNeeds: 16 + 12
    slimNeeds: 12 + 6
    visible: list.length > 0
    Grid {
        anchors.horizontalCenter: parent.horizontalCenter
        columns: card.bar.compact ? 1 : Math.max(card.list.length, 1)
        Repeater {
            model: card.list
            Item {
                id: space
                required property var modelData
                width: card.bar.compact ? 32 : pill.width + 14
                height: card.bar.compact ? pill.height + 9 : card.slim ? 12 : 16
                Rectangle {
                    id: pill
                    anchors.centerIn: parent
                    width: card.bar.compact || !space.modelData.active ? 7 : 18
                    height: !card.bar.compact || !space.modelData.active ? 7 : 18
                    radius: Theme.round(4)
                    color: space.modelData.active ? (Theme.dotted ? Theme.secondary : Theme.primary) : Theme.alpha(Theme.ink, space.modelData.used ? 0.65 : 0.2)
                    Behavior on width { NumberAnimation { duration: 180 } }
                    Behavior on height { NumberAnimation { duration: 180 } }
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Compositor.focusWorkspace(space.modelData.id) }
            }
        }
    }
}
