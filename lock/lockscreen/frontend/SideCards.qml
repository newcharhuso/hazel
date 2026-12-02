pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Pond.System

Item {
    id: root

    required property var theme
    property date now: new Date()
    property bool hour24: false
    property bool wifiConnected: false
    property bool showPassword: false
    property bool interactive: true
    property bool powerInteractive: true
    property bool restartInteractive: false
    property var weather: null
    readonly property color ink: "#fff7e9"
    readonly property color faded: Qt.rgba(1, 247 / 255, 233 / 255, 0.65)
    readonly property int cardWidth: 260
    // Centre of the free space beside the grid at its widest (720px, long passwords).
    readonly property real sideCentre: Math.max(cardWidth / 2 + 12, (width / 2 - 360) / 2)

    signal revealClicked
    signal shutdownClicked
    signal restartClicked

    // Noctalia's own weather cache, so the lock screen makes no network requests.
    FileView {
        id: cache
        path: Quickshell.env("HOME") + "/.cache/noctalia/weather.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const data = JSON.parse(text()).snapshot;
                root.weather = data && data.valid ? data : null;
            } catch (e) { root.weather = null; }
        }
    }

    function icon(code) { return String.fromCodePoint(code); }
    function weatherIcon(code, day) {
        if (code === 0) return icon(day ? 0xF0599 : 0xF0594);
        if (code <= 2) return icon(day ? 0xF0595 : 0xF0F31);
        if (code === 3) return icon(0xF0590);
        if (code <= 48) return icon(0xF0591);
        if (code <= 67) return icon(0xF0597);
        if (code <= 77) return icon(0xF0598);
        if (code <= 82) return icon(0xF0596);
        if (code <= 86) return icon(0xF0598);
        return icon(0xF0593);
    }
    function condition(code) {
        if (code === 0) return "Clear";
        if (code <= 2) return "Partly cloudy";
        if (code === 3) return "Overcast";
        if (code <= 48) return "Fog";
        if (code <= 57) return "Drizzle";
        if (code <= 67) return "Rain";
        if (code <= 77) return "Snow";
        if (code <= 82) return "Showers";
        if (code <= 86) return "Snow showers";
        return "Thunderstorm";
    }
    function upcoming() {
        if (!weather) return [];
        const today = Qt.formatDate(now, "yyyy-MM-dd");
        return weather.forecast_days.filter(d => d.date_iso > today).slice(0, 3);
    }

    component Label: Text {
        renderType: Text.CurveRendering
        color: root.ink
        font.family: root.theme.uiFont
        font.pixelSize: 15
    }

    component Button: Rectangle {
        id: button
        required property int code
        property bool usable: true
        signal clicked
        width: 64; height: 52; radius: 12
        color: mouse.containsMouse && usable ? Qt.rgba(1, 247 / 255, 233 / 255, 0.12) : "transparent"
        opacity: usable ? 1 : 0.35
        Label { anchors.centerIn: parent; text: root.icon(button.code); font.pixelSize: 24 }
        MouseArea {
            id: mouse
            anchors.fill: parent
            enabled: button.usable
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.clicked()
        }
    }

    // The side cards step aside while the password is revealed as a wide row.
    component Side: Column {
        y: (root.height - height) / 2
        spacing: 8
        opacity: root.showPassword ? 0 : 1
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 150 } }
    }

    Side {
        x: root.sideCentre - root.cardWidth / 2

        Card {
            width: root.cardWidth; height: 86
            Label {
                id: time
                x: 18; anchors.verticalCenter: parent.verticalCenter
                text: Qt.formatTime(root.now, root.hour24 ? "HH:mm" : "h:mm AP").split(" ")[0]
                font.pixelSize: 38
            }
            Label {
                visible: !root.hour24
                x: time.x + time.width + 4; y: time.y + time.height - height - 7
                text: Qt.formatTime(root.now, "AP"); color: root.faded; font.pixelSize: 12
            }
            Rectangle {
                anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                width: 58; height: 60; radius: 10; color: "transparent"
                border.width: 1; border.color: Qt.rgba(1, 247 / 255, 233 / 255, 0.14)
                Column {
                    anchors.centerIn: parent
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDate(root.now, "ddd") }
                    Label { anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatDate(root.now, "d"); font.pixelSize: 19 }
                }
            }
        }

        Card {
            width: root.cardWidth; height: 40
            Label { anchors.centerIn: parent; text: Qt.formatDate(root.now, "d MMMM yyyy") }
        }

    }

    Side {
        x: root.width - root.sideCentre - root.cardWidth / 2

        Card {
            visible: root.weather !== null
            width: root.cardWidth; height: weatherColumn.height + 28
            Column {
                id: weatherColumn
                x: 18; y: 14
                width: parent.width - 36
                spacing: 8
                Row {
                    spacing: 14
                    Label {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.weather ? root.weatherIcon(root.weather.current.weather_code, root.weather.current.is_day) : ""
                        font.pixelSize: 38
                    }
                    Column {
                        Label { text: root.weather ? Math.round(root.weather.current.temperature_c) + "°C" : ""; font.pixelSize: 28 }
                        Label { text: root.weather ? root.condition(root.weather.current.weather_code) : ""; color: root.faded; font.pixelSize: 13 }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: Qt.rgba(1, 247 / 255, 233 / 255, 0.14) }
                Repeater {
                    model: root.upcoming()
                    delegate: Item {
                        id: day
                        required property var modelData
                        width: weatherColumn.width; height: 22
                        Label { text: Qt.formatDate(new Date(day.modelData.date_iso + "T12:00:00"), "ddd"); color: root.faded }
                        Label { x: 62; text: root.weatherIcon(day.modelData.weather_code, true); font.pixelSize: 17 }
                        Label {
                            anchors.right: parent.right
                            text: Math.round(day.modelData.temperature_min_c) + " / " + Math.round(day.modelData.temperature_max_c) + "°"
                        }
                    }
                }
            }
        }
    }

    Row {
        x: (parent.width - width) / 2
        y: parent.height - height - 28
        spacing: 8

        Card {
            width: 180; height: 68
            visible: root.wifiConnected || Battery.present
            Row {
                anchors.centerIn: parent
                spacing: 24
                Label { visible: root.wifiConnected; text: root.icon(0xF05A9); font.pixelSize: 20 }
                Label { visible: Battery.present; text: root.icon(0xF0079) + " " + Battery.percentage + "%" }
            }
        }
        Card {
            width: root.cardWidth; height: 68
            Row {
                anchors.centerIn: parent
                spacing: 10
                Button {
                    objectName: "revealButton"
                    code: root.showPassword ? 0xF0208 : 0xF0209
                    usable: root.interactive
                    onClicked: root.revealClicked()
                }
                Button {
                    objectName: "restartButton"
                    code: 0xF0709
                    usable: root.restartInteractive && root.powerInteractive
                    onClicked: root.restartClicked()
                }
                Button {
                    objectName: "shutdownButton"
                    code: 0xF0425
                    usable: root.powerInteractive
                    onClicked: root.shutdownClicked()
                }
            }
        }
    }
}
