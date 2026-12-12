import QtQuick
import Quickshell
import qs.core

// The rows of a tray item's own menu. The one who holds this keeps the trail of opened submenus.
Column {
    id: root

    required property var bar
    property var item: null
    property var trail: []
    readonly property var handle: trail.length ? trail[trail.length - 1] : item?.menu ?? null
    width: parent ? parent.width : 0
    spacing: 6

    QsMenuOpener { id: opener; menu: root.handle }
    Repeater {
        model: opener.children
        Rectangle {
            id: row
            required property var modelData
            width: root.width
            height: modelData.isSeparator ? 5 : 30
            radius: Theme.round(8)
            color: !modelData.isSeparator && area.containsMouse && modelData.enabled ? Theme.soft : "transparent"
            Rectangle { visible: row.modelData.isSeparator; anchors.centerIn: parent; width: parent.width; height: 1; color: Theme.line }
            Label {
                visible: !row.modelData.isSeparator
                anchors.verticalCenter: parent.verticalCenter
                x: 10; width: parent.width - 36
                text: (row.modelData.checkState === Qt.Checked ? "✓ " : "") + row.modelData.text
                font.pixelSize: 12
                opacity: row.modelData.enabled ? 1 : 0.45
            }
            Glyph { visible: row.modelData.hasChildren; anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter } code: 0xEA61; size: 14 }
            MouseArea {
                id: area
                anchors.fill: parent
                hoverEnabled: true
                enabled: !row.modelData.isSeparator && row.modelData.enabled
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    if (row.modelData.hasChildren) root.trail = root.trail.concat([row.modelData]);
                    else { row.modelData.triggered(); root.bar.close(); }
                }
            }
        }
    }
}
