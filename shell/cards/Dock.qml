import QtQuick
import Quickshell
import qs.core
import qs.widgets

Card {
    id: card
    padding: bar.compact ? 8 : 13
    readonly property int size: bar.compact ? 36 : 48
    readonly property int cells: bar.compact ? Apps.model.apps.length : Math.max(9, Math.ceil(Apps.model.apps.length / 3) * 3)

    Grid {
        anchors.horizontalCenter: parent.horizontalCenter
        columns: card.bar.compact ? 1 : 3
        spacing: card.bar.compact ? 8 : 12
        Repeater {
            model: card.cells
            Item {
                id: cell
                required property int index
                readonly property var app: Apps.model.apps[index] ?? null
                readonly property bool running: app !== null && (app.windows.length > 0 || app.tray !== null)
                width: card.size; height: card.size
                Rectangle { anchors.centerIn: parent; width: 4; height: 4; radius: 2; color: Theme.alpha(Theme.ink, 0.3); visible: cell.app === null }
                Rectangle {
                    anchors.fill: parent
                    visible: cell.app !== null
                    radius: width / 2
                    color: cell.app?.active ? Theme.alpha(Theme.ink, 0.2) : (cell.running ? Theme.soft : "transparent")
                    border.color: cell.running ? Theme.alpha(Theme.ink, 0.32) : Theme.line
                    scale: area.containsMouse ? 1.07 : 1
                    Behavior on scale { NumberAnimation { duration: 120 } }
                    Image {
                        anchors.centerIn: parent
                        width: parent.width * 0.5; height: width
                        sourceSize: Qt.size(64, 64)
                        property string failed: "" // an icon that would not load
                        readonly property string wanted: cell.app ? Apps.icon(cell.app.id) : ""
                        source: wanted !== "" && wanted === failed ? Quickshell.iconPath("application-x-executable") : wanted
                        onStatusChanged: if (status === Image.Error && source.toString() === wanted) failed = wanted
                        opacity: cell.running ? 1 : 0.8
                    }
                    Rectangle {
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 3 }
                        width: 4; height: 4; radius: 2; color: Theme.primary; visible: cell.running
                    }
                }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    enabled: cell.app !== null
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                    cursorShape: Qt.PointingHandCursor
                    onContainsMouseChanged: card.bar.hint(containsMouse ? cell : null, cell.app ? [cell.app.tray?.title || cell.app.id] : [])
                    onClicked: event => {
                        if (event.button === Qt.RightButton) card.bar.open("dock", cell, cell.app.cls);
                        else if (event.button === Qt.MiddleButton) DesktopEntries.heuristicLookup(cell.app.id)?.execute();
                        else Apps.launch(cell.app);
                    }
                }
            }
        }
    }
}
