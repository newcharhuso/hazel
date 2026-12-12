import QtQuick
import qs.core
import qs.widgets
import "../WeatherIcons.js" as Icons

// The weather in full: now, the next day hour by hour, and the week.
Menu {
    id: menu
    menuWidth: 400
    readonly property var info: Sky.now
    readonly property var today: info?.forecast_days?.[0] ?? null
    readonly property var days: info?.forecast_days ?? []
    readonly property var hours: info?.hours ?? []
    // The week's coldest and warmest, which each day's bar is drawn between.
    readonly property real low: days.length ? Math.min(...days.map(d => d.temperature_min_c)) : 0
    readonly property real high: days.length ? Math.max(...days.map(d => d.temperature_max_c)) : 1
    property date clock: new Date()
    readonly property bool old: info?.updated !== undefined && clock.getTime() - info.updated > 2 * 3600000
    title: info?.location_name || "Weather"
    property bool setting: false // choosing where it is for
    tools: [
        IconButton { code: 0xEAE8; prominent: menu.setting; onClicked: menu.setting = !menu.setting },
        IconButton { code: 0xEB13; onClicked: Sky.update() }
    ]
    Component.onCompleted: if (!info?.updated || Date.now() - info.updated > 600000) Sky.refresh()
    Timer { interval: 30000; running: true; repeat: true; onTriggered: menu.clock = new Date() }

    function degrees(value) { return value === undefined ? "–" : Math.round(value) + "°"; }
    // "2026-12-08T14:00", in the place's own time
    function time(iso) {
        if (!iso) return "–";
        const hour = Number(iso.slice(11, 13)), minute = iso.slice(14, 16);
        return Config.hour24 ? iso.slice(11, 16) : (hour % 12 || 12) + (minute === "00" ? "" : ":" + minute) + (hour < 12 ? " am" : " pm");
    }

    component Fact: Rectangle {
        property int code
        property string name
        property string value
        width: (menu.view.width - 6) / 2; height: 40; radius: Theme.round(10)
        color: Theme.soft
        Glyph { x: 10; anchors.verticalCenter: parent.verticalCenter; code: parent.code; size: 16; color: Theme.faded }
        Column {
            x: 36; anchors.verticalCenter: parent.verticalCenter
            Label { text: parent.parent.name; font.pixelSize: 10; color: Theme.faded }
            Label { text: parent.parent.value; font.pixelSize: 12 }
        }
    }
    component Heading: Label { topPadding: 6; font.family: Theme.display; font.pixelSize: Theme.dotted ? 14 : 11; font.bold: Theme.dotted; color: Theme.faded }

    WeatherSetup { width: parent.width; visible: menu.setting || !Sky.wanted }
    Rectangle { width: parent.width; height: 1; color: Theme.line; visible: menu.setting && menu.info !== null }
    Label {
        visible: !menu.info && Sky.wanted !== null
        width: parent.width; wrapMode: Text.Wrap
        text: Sky.trouble || "No weather yet."
        font.pixelSize: 12; color: Theme.faded
    }
    Row {
        visible: menu.info !== null
        spacing: 14
        Glyph { anchors.verticalCenter: parent.verticalCenter; code: menu.info ? Icons.glyph(menu.info.current.weather_code, menu.info.current.is_day) : 32; size: 44; color: Theme.primary }
        Label { anchors.verticalCenter: parent.verticalCenter; text: menu.degrees(menu.info?.current.temperature_c); font.pixelSize: Theme.dotted ? 46 : 40; font.weight: Theme.dotted ? Font.Light : Font.DemiBold }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            Label { text: menu.info ? Icons.words(menu.info.current.weather_code) : ""; font.pixelSize: 14 }
            Label { text: menu.today ? "High " + menu.degrees(menu.today.temperature_max_c) + "  ·  low " + menu.degrees(menu.today.temperature_min_c) : ""; font.pixelSize: 11; color: Theme.faded }
        }
    }
    Grid {
        visible: menu.info?.current.feels_c !== undefined
        columns: 2
        spacing: 6
        Fact { code: 0xEB38; name: "Feels like"; value: menu.degrees(menu.info?.current.feels_c) }
        Fact { code: 0xEC34; name: "Wind"; value: Math.round(menu.info?.current.wind_kmh ?? 0) + " km/h" }
        Fact { code: 0xEA97; name: "Humidity"; value: Math.round(menu.info?.current.humidity ?? 0) + "%" }
        Fact { code: 0xEF1C; name: "Sunrise · sunset"; value: menu.time(menu.today?.sunrise) + " · " + menu.time(menu.today?.sunset) }
    }

    Heading { visible: menu.hours.length > 0; text: "Next 24 hours" }
    ListView {
        id: strip
        visible: menu.hours.length > 0
        width: parent.width; height: 74
        orientation: ListView.Horizontal
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: menu.hours
        delegate: Column {
            required property var modelData
            width: 46
            spacing: 4
            Label { anchors.horizontalCenter: parent.horizontalCenter; text: menu.time(modelData.time); font.pixelSize: 10; color: Theme.faded }
            Glyph { anchors.horizontalCenter: parent.horizontalCenter; code: Icons.glyph(modelData.weather_code, modelData.is_day); size: 17 }
            Label { anchors.horizontalCenter: parent.horizontalCenter; text: menu.degrees(modelData.temperature_c); font.pixelSize: 12 }
            Label { anchors.horizontalCenter: parent.horizontalCenter; text: modelData.rain >= 10 ? modelData.rain + "%" : " "; font.pixelSize: 10; color: Theme.blue }
        }
        // A mouse wheel only turns one way; here it moves along the hours.
        WheelHandler {
            onWheel: event => strip.contentX = Math.max(0, Math.min(strip.contentWidth - strip.width, strip.contentX - (event.angleDelta.y || event.angleDelta.x) / 2))
        }
    }

    Heading { visible: menu.days.length > 0; text: "This week" }
    Repeater {
        model: menu.days
        Item {
            id: day
            required property var modelData
            required property int index
            width: parent.width; height: 22
            readonly property real span: Math.max(1, menu.high - menu.low)
            Label { anchors.verticalCenter: parent.verticalCenter; text: day.index === 0 ? "Today" : Config.date(new Date(day.modelData.date_iso + "T12:00:00"), "ddd"); font.pixelSize: 12 }
            Glyph { x: 62; anchors.verticalCenter: parent.verticalCenter; code: Icons.glyph(day.modelData.weather_code, true); size: 15 }
            Label { x: 86; width: 36; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight; text: day.modelData.rain >= 10 ? day.modelData.rain + "%" : ""; font.pixelSize: 10; color: Theme.blue }
            Label { x: 128; width: 34; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight; text: menu.degrees(day.modelData.temperature_min_c); font.pixelSize: 12; color: Theme.faded }
            Rectangle {
                id: track
                x: 172; width: parent.width - x - 44; height: 5; radius: Theme.round(2.5)
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.soft
                Rectangle {
                    x: (day.modelData.temperature_min_c - menu.low) / day.span * track.width
                    width: Math.max(5, (day.modelData.temperature_max_c - day.modelData.temperature_min_c) / day.span * track.width)
                    height: parent.height; radius: Theme.round(2.5)
                    color: Theme.primary
                }
            }
            Label { anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: menu.degrees(day.modelData.temperature_max_c); font.pixelSize: 12 }
        }
    }
    // An old forecast is said to be old.
    Label {
        visible: menu.info !== null
        width: parent.width; wrapMode: Text.Wrap; topPadding: 4
        text: (Sky.failed ? "Could not refresh. " : "") + (menu.info?.updated === undefined ? "From an earlier session" : "Updated " + Config.time(new Date(menu.info.updated))) + "  ·  open-meteo.com"
        font.pixelSize: 10
        color: Sky.failed || menu.old ? Theme.error : Theme.faded
    }
}
