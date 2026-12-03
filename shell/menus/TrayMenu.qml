import QtQuick
import Quickshell
import qs.core
import qs.widgets

// A tray item's own menu; submenus open in place.
Menu {
    id: menu
    readonly property var item: bar.menuArg
    property var trail: []
    readonly property var handle: trail.length ? trail[trail.length - 1] : item?.menu ?? null
    title: trail.length ? trail[trail.length - 1].text : (item?.tooltipTitle || item?.title || item?.id || "Tray")
    menuWidth: 300
    tools: [ IconButton { code: 0xEA60; visible: menu.trail.length > 0; onClicked: menu.trail = menu.trail.slice(0, -1) } ]
    QsMenuOpener { id: opener; menu: menu.handle }
    Repeater {
        model: opener.children
        Rectangle {
            id: row
            required property var modelData
            width: parent.width
            height: modelData.isSeparator ? 5 : 30
            radius: 8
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
                    if (row.modelData.hasChildren) menu.trail = menu.trail.concat([row.modelData]);
                    else { row.modelData.triggered(); menu.bar.close(); }
                }
            }
        }
    }
}
