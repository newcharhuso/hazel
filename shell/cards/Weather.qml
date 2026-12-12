import QtQuick
import qs.core
import qs.widgets
import "../WeatherIcons.js" as Icons

Card {
    id: card
    // Slim: no forecast row and no wording, just the picture, the temperature and the place.
    readonly property bool forecast: !slim
    fullNeeds: 170
    slimNeeds: 80
    readonly property var info: Sky.now
    readonly property bool shown: info !== null
    padding: 10
    Component.onCompleted: bar.register("weather", card)
    // A click anywhere on it gives the weather in full.
    MouseArea { width: parent.width; height: shownColumn.height; cursorShape: Qt.PointingHandCursor; onClicked: card.bar.open("weather", card, null) }
    Column {
        id: shownColumn
        width: parent.width
        spacing: 6
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 12
            DotGlyph { visible: Theme.dotted && card.info !== null; anchors.verticalCenter: parent.verticalCenter; code: card.info?.current.weather_code ?? 0; day: card.info?.current.is_day ?? true; size: 40 }
            Glyph { visible: !Theme.dotted; anchors.verticalCenter: parent.verticalCenter; code: card.info ? Icons.glyph(card.info.current.weather_code, card.info.current.is_day) : 32; size: 30 }
            Label { anchors.verticalCenter: parent.verticalCenter; text: card.info ? Math.round(card.info.current.temperature_c) + "°" : ""; font.pixelSize: Theme.dotted ? 32 : 27; font.weight: Theme.dotted ? Font.Light : Font.DemiBold }
        }
        Label {
            visible: card.forecast
            width: parent.width - 20; x: 10; horizontalAlignment: Text.AlignHCenter
            text: !card.info ? "" : Icons.words(card.info.current.weather_code)
                + (card.info.current.feels_c === undefined ? "" : " · feels " + Math.round(card.info.current.feels_c) + "°")
            font.pixelSize: 11
        }
        Label { width: parent.width - 20; x: 10; horizontalAlignment: Text.AlignHCenter; text: card.info?.location_name ?? ""; font.pixelSize: 11; color: Theme.faded }
        Row {
            visible: card.forecast
            anchors.horizontalCenter: parent.horizontalCenter
            Repeater {
                model: card.info ? card.info.forecast_days.slice(0, 5) : []
                Item {
                    required property var modelData
                    width: 38; height: day.height
                    Column {
                    id: day
                    width: parent.width
                    spacing: 3
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: Config.date(new Date(modelData.date_iso + "T12:00:00"), "ddd").slice(0, 2); font.pixelSize: 10; color: Theme.faded }
                    DotGlyph { visible: Theme.dotted; anchors.horizontalCenter: parent.horizontalCenter; code: modelData.weather_code; size: 24 }
                    Glyph { visible: !Theme.dotted; anchors.horizontalCenter: parent.horizontalCenter; code: Icons.glyph(modelData.weather_code, true); size: 15 }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: Math.round(modelData.temperature_max_c) + "°"; font.pixelSize: 10 }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: Math.round(modelData.temperature_min_c) + "°"; font.pixelSize: 10; color: Theme.faded }
                    }
                }
            }
        }
    }
}
