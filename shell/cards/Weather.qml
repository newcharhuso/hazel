import QtQuick
import qs.core
import qs.widgets
import "../WeatherIcons.js" as Icons

Card {
    id: card
    property bool forecast: true
    readonly property var info: Sky.now
    readonly property bool shown: info !== null
    padding: 10
    Column {
        width: parent.width
        spacing: 6
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 12
            Glyph { anchors.verticalCenter: parent.verticalCenter; code: card.info ? Icons.glyph(card.info.current.weather_code, card.info.current.is_day) : 32; size: 30 }
            Label { anchors.verticalCenter: parent.verticalCenter; text: card.info ? Math.round(card.info.current.temperature_c) + "°" : ""; font.pixelSize: 27 }
        }
        Label { width: parent.width - 20; x: 10; horizontalAlignment: Text.AlignHCenter; text: card.info?.location_name ?? ""; font.pixelSize: 11; color: Theme.faded }
        Row {
            visible: card.forecast
            anchors.horizontalCenter: parent.horizontalCenter
            Repeater {
                model: card.info ? card.info.forecast_days.slice(0, 5) : []
                Column {
                    required property var modelData
                    width: 38
                    spacing: 3
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: Config.date(new Date(modelData.date_iso + "T12:00:00"), "ddd").slice(0, 2); font.pixelSize: 10; color: Theme.faded }
                    Glyph { anchors.horizontalCenter: parent.horizontalCenter; code: Icons.glyph(modelData.weather_code, true); size: 15 }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: Math.round(modelData.temperature_max_c) + "°"; font.pixelSize: 10 }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: Math.round(modelData.temperature_min_c) + "°"; font.pixelSize: 10; color: Theme.faded }
                }
            }
        }
    }
}
