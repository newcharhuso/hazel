import QtQuick
import qs.core
import qs.widgets

// The remaining tray items, led by an icon for whatever is listening or watching.
Card {
    id: card
    readonly property var alerts: [
        { code: 0xEAF0, title: "Microphone in use", who: System.privacy.mic },
        { code: 0xED22, title: "Camera in use", who: System.privacy.camera },
        { code: 0xED18, title: "Screen being captured", who: System.privacy.screen }
    ].filter(a => a.who && a.who.length > 0)
    padding: bar.compact ? 4 : 6
    visible: alerts.length + Apps.model.tray.length > 0
    Grid {
        anchors.horizontalCenter: parent.horizontalCenter
        columns: card.bar.compact ? 1 : 3
        spacing: card.bar.compact ? 0 : 8
        Repeater {
            model: card.alerts
            Tile {
                required property var modelData
                bar: card.bar
                code: modelData.code
                tint: Theme.error
                color: Theme.alpha(Theme.error, 0.18)
                tip: [modelData.title].concat(modelData.who)
            }
        }
        Repeater {
            model: Apps.model.tray
            Tile {
                id: item
                required property var modelData
                bar: card.bar
                chosen: card.bar.menuSpot === item
                tip: [modelData.tooltipTitle || modelData.title || modelData.id]
                onClicked: {
                    if (modelData.onlyMenu) card.bar.open("tray", item, modelData);
                    else modelData.activate();
                }
                onRightClicked: if (modelData.hasMenu) card.bar.open("tray", item, modelData)
                Image { anchors.centerIn: parent; width: 18; height: 18; sourceSize: Qt.size(36, 36); source: item.modelData.icon }
            }
        }
    }
}
