pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Pond.System

Item {
    id: root

    required property var theme
    property Item backdrop: null // the wallpaper, blurred behind the cards
    property date now: new Date()
    property bool hour24: false
    property bool wifiConnected: false
    property bool showPassword: false
    property bool interactive: true
    property bool powerInteractive: true
    property bool restartInteractive: false
    property string armedPower: ""
    property var weather: null
    readonly property color ink: theme.ink
    readonly property color faded: theme.faded
    readonly property int rowHeight: 96
    // Whatever is playing, else the first player that has a track.
    readonly property var player: {
        const list = Mpris.players.values;
        return list.find(p => p.isPlaying && p.trackTitle) ?? list.find(p => p.trackTitle) ?? null;
    }

    signal revealClicked
    signal shutdownClicked
    signal restartClicked

    // The weather the shell last fetched (or Noctalia's, without the Hazel shell), so the lock screen makes no
    // network requests.
    property var ownWeather: null
    property var otherWeather: null
    readonly property var latest: ownWeather ?? otherWeather
    onLatestChanged: weather = latest

    // Covers a player only gives a web address for are fetched by the Hazel shell and read from its cache.
    property var kept: null
    FileView {
        path: Quickshell.env("HOME") + "/.cache/hazel/art/cover.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try { root.kept = JSON.parse(text()); } catch (e) { root.kept = null; }
        }
    }
    readonly property string artwork: {
        const url = player?.trackArtUrl ?? "";
        if (url.startsWith("file://")) return url;
        return url !== "" && kept?.url === url ? "file://" + kept.file : "";
    }

    function snapshot(text) {
        try {
            const data = JSON.parse(text).snapshot;
            return data && data.valid ? data : null;
        } catch (e) { return null; }
    }
    FileView {
        path: Quickshell.env("HOME") + "/.cache/hazel/weather.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.ownWeather = root.snapshot(text())
    }
    FileView {
        path: Quickshell.env("HOME") + "/.cache/noctalia/weather.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.otherWeather = root.snapshot(text())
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
        property bool chosen: false
        signal clicked
        width: 64; height: 52; radius: root.theme.own ? 0 : 12
        color: chosen ? Qt.alpha(root.theme.blink, 0.35) : mouse.containsMouse && usable ? root.theme.hover : "transparent"
        opacity: usable ? 1 : 0.35
        Label { anchors.centerIn: parent; font.family: root.theme.iconFont; text: root.icon(button.code); font.pixelSize: 24 }
        MouseArea {
            id: mouse
            anchors.fill: parent
            enabled: button.usable
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.clicked()
        }
    }

    // The clock sits above the password grid, everything else in one row below it.
    Card {
        theme: root.theme
        backdrop: root.backdrop
        x: (parent.width - width) / 2
        y: 56
        width: 380; height: 152
        Column {
            anchors.centerIn: parent
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: 6
                Label {
                    id: time
                    text: root.hour24 ? Qt.formatTime(root.now, "HH:mm") : Qt.formatTime(root.now, "h:mm AP").split(" ")[0]
                    font.family: root.theme.displayFont
                    font.bold: root.theme.dotsReady
                    font.pixelSize: 72
                }
                Label {
                    visible: !root.hour24
                    anchors.baseline: time.baseline
                    text: Qt.formatTime(root.now, "AP"); color: root.faded; font.pixelSize: 18
                }
            }
            Label {
                anchors.horizontalCenter: parent.horizontalCenter
                text: root.now.toLocaleDateString(Qt.locale(), "dddd, d MMMM")
                color: root.faded; font.pixelSize: 18
            }
        }
    }

    // Media controls, so music can be paused without unlocking. As wide as the row of cards under it.
    Card {
        theme: root.theme
        backdrop: root.backdrop
        visible: root.player !== null
        x: below.x
        y: below.y - 8 - height
        width: below.width; height: 76
        Rectangle {
            id: art
            x: 12; anchors.verticalCenter: parent.verticalCenter
            width: 52; height: 52; radius: root.theme.own ? 0 : 8; clip: true
            color: root.theme.tint
            // Only local files: the lock screen makes no network requests.
            Image {
                id: cover
                anchors.fill: parent
                source: root.artwork
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: 104; sourceSize.height: 104
            }
            Label { anchors.centerIn: parent; visible: cover.status !== Image.Ready; font.family: root.theme.iconFont; text: root.icon(0xF075A); font.pixelSize: 24 }
        }
        Column {
            x: 76; anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - transport.width - 12
            spacing: 2
            Label { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: root.player?.trackTitle ?? "" }
            Label { width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText; text: root.player?.trackArtist ?? ""; color: root.faded; font.pixelSize: 13 }
        }
        Row {
            id: transport
            anchors { right: parent.right; rightMargin: 4; verticalCenter: parent.verticalCenter }
            Button {
                objectName: "previousButton"
                code: 0xF04AE
                usable: root.interactive && (root.player?.canGoPrevious ?? false)
                onClicked: root.player.previous()
            }
            Button {
                objectName: "playButton"
                code: root.player?.isPlaying ? 0xF03E4 : 0xF040A
                usable: root.interactive && (root.player?.canTogglePlaying ?? false)
                onClicked: root.player.togglePlaying()
            }
            Button {
                objectName: "nextButton"
                code: 0xF04AD
                usable: root.interactive && (root.player?.canGoNext ?? false)
                onClicked: root.player.next()
            }
        }
    }

    Row {
        id: below
        x: (parent.width - width) / 2
        y: parent.height - height - 40
        spacing: 8

        Card {
            theme: root.theme
            backdrop: root.backdrop
            visible: root.weather !== null
            width: weatherRow.width + 40; height: root.rowHeight
            Row {
                id: weatherRow
                anchors.centerIn: parent
                spacing: 18
                Label {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.weather ? root.weatherIcon(root.weather.current.weather_code, root.weather.current.is_day) : ""
                    font.pixelSize: 36
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 100
                    Label { text: root.weather ? Math.round(root.weather.current.temperature_c) + "°C" : ""; font.pixelSize: 26 }
                    Label {
                        width: parent.width; elide: Text.ElideRight
                        text: root.weather ? root.condition(root.weather.current.weather_code) : ""
                        color: root.faded; font.pixelSize: 12
                    }
                }
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 1; height: 56; color: root.theme.line
                }
                Repeater {
                    model: root.upcoming()
                    delegate: Column {
                        id: day
                        required property var modelData
                        anchors.verticalCenter: parent.verticalCenter
                        width: 58
                        spacing: 3
                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: new Date(day.modelData.date_iso + "T12:00:00").toLocaleDateString(Qt.locale(), "ddd"); color: root.faded; font.pixelSize: 13 }
                        Label { anchors.horizontalCenter: parent.horizontalCenter; text: root.weatherIcon(day.modelData.weather_code, true); font.pixelSize: 19 }
                        Label {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Math.round(day.modelData.temperature_min_c) + "/" + Math.round(day.modelData.temperature_max_c) + "°"
                            font.pixelSize: 13
                        }
                    }
                }
            }
        }
        Card {
            theme: root.theme
            backdrop: root.backdrop
            width: 120; height: root.rowHeight
            visible: root.wifiConnected || Battery.present
            Column {
                anchors.centerIn: parent
                spacing: 8
                Label { anchors.horizontalCenter: parent.horizontalCenter; visible: root.wifiConnected; font.family: root.theme.iconFont; text: root.icon(0xF05A9); font.pixelSize: 22 }
                Label { anchors.horizontalCenter: parent.horizontalCenter; visible: Battery.present; font.family: root.theme.iconFont; text: root.icon(0xF0079) + " " + Battery.percentage + "%" }
            }
        }
        Card {
            theme: root.theme
            backdrop: root.backdrop
            width: 232; height: root.rowHeight
            Row {
                anchors.centerIn: parent
                spacing: 8
                Button {
                    objectName: "revealButton"
                    code: root.showPassword ? 0xF0208 : 0xF0209
                    usable: root.interactive
                    onClicked: root.revealClicked()
                }
                Button {
                    objectName: "restartButton"
                    chosen: root.armedPower === "restart"
                    code: 0xF0709
                    usable: root.restartInteractive && root.powerInteractive
                    onClicked: root.restartClicked()
                }
                Button {
                    objectName: "shutdownButton"
                    chosen: root.armedPower === "shutdown"
                    code: 0xF0425
                    usable: root.powerInteractive
                    onClicked: root.shutdownClicked()
                }
            }
        }
    }
}
