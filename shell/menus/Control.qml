import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Networking
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import Quickshell.Services.UPower
import qs.core
import qs.widgets

// Everything one reaches for, in one place: switches, sound, screens, what is playing.
Menu {
    id: menu

    // A full menu asked for from here takes the switches' place; the rest of the panel stays.
    property string page: ""
    readonly property var pages: ({
        network: "Network.qml", bluetooth: "Bluetooth.qml", notifications: "Notifications.qml", audio: "Audio.qml",
        display: "Display.qml", battery: "Battery.qml", media: "Media.qml", session: "Session.qml"
    })
    function show(kind) {
        if (!pages[kind]) return;
        view.contentY = 0;
        page = kind;
        inner.setSource(Qt.resolvedUrl(pages[kind]), { bar: bar, back: () => menu.leave() });
        inner.forceActiveFocus();
    }
    function leave() {
        page = "";
        forceActiveFocus();
    }
    // 0 shows the switches, 1 the opened menu; the one fades out as the other slides in.
    property real reveal: page === "" ? 0 : 1
    Behavior on reveal { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
    onRevealChanged: if (reveal === 0 && page === "") inner.source = "" // gone only once out of sight
    title: "Control center"
    titleCode: 0xEC38
    menuWidth: 420

    readonly property var wifi: Networking.devices.values.find(d => d.type === DeviceType.Wifi) ?? null
    readonly property var network: wifi ? [...wifi.networks.values].find(n => n.connected) ?? null : null
    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var paired: Bluetooth.devices.values.find(d => d.connected) ?? null
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource
    readonly property var battery: UPower.displayDevice
    readonly property bool present: battery?.isLaptopBattery ?? false
    readonly property var player: Mpris.players.values.find(p => p.isPlaying && p.trackTitle)
        ?? Mpris.players.values.find(p => p.trackTitle) ?? null
    PwObjectTracker { objects: [menu.sink, menu.source] }

    tools: [
        IconButton { code: 0xEAE2; onClicked: { menu.bar.close(); Quickshell.execDetached([Config.lock]); } },
        IconButton { code: 0xEB0D; onClicked: menu.show("session") }
    ]

    // A switch with its state; the arrow opens the full menu for it.
    component Quick: Rectangle {
        id: quick
        property int code: 0
        property string title: ""
        property string detail: ""
        property bool on: false
        property string more: ""
        readonly property color content: on ? Theme.primaryInk : Theme.ink
        signal clicked
        width: Math.floor((menu.width - 12) / 3)
        height: 62
        radius: 13
        color: on ? Theme.primary : Theme.alpha(Theme.ink, area.containsMouse ? 0.13 : 0.07)
        border.width: 1
        border.color: Theme.alpha(Theme.ink, 0.1)
        Behavior on color { ColorAnimation { duration: 130 } }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: event => event.button === Qt.RightButton && quick.more ? menu.show(quick.more) : quick.clicked()
        }
        Glyph { x: 10; y: 8; code: Math.max(quick.code, 32); size: 17; color: quick.content }
        IconButton {
            visible: quick.more !== ""
            anchors { right: parent.right; top: parent.top; margins: 3 }
            width: 26; height: 24
            code: 0xEA61
            tint: quick.content
            onClicked: menu.show(quick.more)
        }
        Column {
            x: 10
            width: parent.width - 16
            anchors { bottom: parent.bottom; bottomMargin: 6 }
            Label { width: parent.width; text: quick.title; font.pixelSize: 11; color: quick.content }
            Label { width: parent.width; text: quick.detail; font.pixelSize: 9; color: Theme.alpha(quick.content, 0.72) }
        }
    }

    // The switches, sound and night light: the stretch an opened menu takes over.
    Item {
        width: parent.width
        height: upper.implicitHeight
        Column {
            id: upper
            width: parent.width
            spacing: 6
            opacity: Math.max(0, 1 - 2.5 * menu.reveal) // still laid out when unseen, so the stretch keeps its height
            transform: Translate { x: -24 * menu.reveal }
            enabled: menu.page === ""
            Flow {
                width: parent.width
                spacing: 6
                Quick {
                    code: Networking.wifiEnabled ? 0xEB52 : 0xECFA
                    title: "Wi-Fi"
                    on: Networking.wifiEnabled
                    detail: !on ? "Off" : menu.network?.name ?? "Not connected"
                    more: "network"
                    onClicked: Networking.wifiEnabled = !Networking.wifiEnabled
                }
                Quick {
                    visible: menu.adapter !== null
                    code: on ? 0xEA37 : 0xECEB
                    title: "Bluetooth"
                    on: menu.adapter?.enabled ?? false
                    detail: !on ? "Off" : menu.paired?.name ?? "On"
                    more: "bluetooth"
                    onClicked: menu.adapter.enabled = !menu.adapter.enabled
                }
                Quick {
                    visible: Vpn.installed
                    code: Vpn.connected ? 0xEB22 : 0xECF8
                    title: "VPN"
                    on: Vpn.connected
                    detail: Vpn.connected ? Vpn.location?.city ?? "Connected" : Vpn.busy ? "Working…" : Vpn.state === "unknown" ? "No answer" : "Not protected"
                    more: "network"
                    onClicked: Vpn.toggle()
                }
                Quick {
                    code: on ? 0xECE9 : 0xEA35
                    title: "Do Not Disturb"
                    on: Store.dnd
                    detail: on ? "No popups" : "Popups on"
                    more: "notifications"
                    onClicked: { Store.dnd = !Store.dnd; Store.save(); }
                }
                Quick {
                    code: 0xEF0E
                    title: "Keep awake"
                    on: Idle.caffeine
                    detail: on ? "No idle lock" : "Off"
                    onClicked: Idle.caffeine = !Idle.caffeine
                }
                Quick {
                    code: 0xEAF8
                    title: "Night light"
                    on: Displays.nightAny
                    detail: !on ? "Off" : Displays.names.every(n => Displays.night(n).on) ? "On" : "On one screen"
                    more: "display"
                    onClicked: Displays.toggleNight()
                }
                Quick {
                    visible: menu.source !== null
                    readonly property bool muted: menu.source?.audio?.muted ?? false
                    code: muted ? 0xED16 : 0xEAF0
                    title: "Microphone"
                    on: !muted
                    detail: muted ? "Muted" : "Live"
                    more: "audio"
                    onClicked: menu.source.audio.muted = !muted
                }
                Quick {
                    code: PowerProfiles.profile === PowerProfile.Performance ? 0xEC45 : PowerProfiles.profile === PowerProfile.PowerSaver ? 0xED4F : 0xEBC2
                    title: "Power"
                    detail: PowerProfiles.profile === PowerProfile.Performance ? "Performance" : PowerProfiles.profile === PowerProfile.PowerSaver ? "Power saver" : "Balanced"
                    more: "battery"
                    onClicked: menu.show("battery")
                }
                Quick {
                    visible: menu.present
                    code: UPower.onBattery ? 0xEA31 : 0xEA33
                    title: "Battery"
                    detail: !menu.present ? "" : Math.round(menu.battery.percentage * 100) + "%"
                        + (Math.abs(menu.battery.changeRate) > 0.05 ? " · " + Math.abs(menu.battery.changeRate).toFixed(1) + " W" : "")
                    more: "battery"
                    onClicked: menu.show("battery")
                }
            }

            Label { topPadding: 6; text: "Volume"; font.pixelSize: 11; color: Theme.faded }
            Slide {
                code: menu.sink?.audio?.muted ? 0xF1C3 : 0xEB51
                value: menu.sink?.audio?.volume ?? 0
                onTapped: if (menu.sink?.audio) menu.sink.audio.muted = !menu.sink.audio.muted
                onMoved: v => { if (menu.sink?.audio) menu.sink.audio.volume = v; }
            }

            Item { width: 1; height: 2 }
            NightLight { bar: menu.bar }
        }
        Rectangle {
            anchors.fill: parent
            visible: menu.reveal > 0
            enabled: menu.page !== ""
            opacity: Math.max(0, (menu.reveal - 0.25) / 0.75)
            transform: Translate { x: 36 * (1 - menu.reveal) }
            radius: 13
            color: Theme.alpha(Theme.ink, 0.04)
            border.width: 1
            border.color: Theme.alpha(Theme.ink, 0.1)
            clip: true
            Loader { id: inner; anchors { fill: parent; margins: 7 } }
        }
    }

    Brightness { bar: menu.bar }

    // What is playing, led by its cover; a click opens the full player.
    Rectangle {
        visible: menu.player !== null
        width: parent.width
        height: 72
        radius: 12
        color: Theme.alpha(Theme.ink, opener.containsMouse ? 0.11 : 0.06)
        border.width: 1
        border.color: Theme.alpha(Theme.ink, 0.08)
        MouseArea { id: opener; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: menu.show("media") }
        Art { id: cover; x: 8; anchors.verticalCenter: parent.verticalCenter; size: 56; radius: 9; player: menu.player }
        Column {
            x: cover.x + cover.width + 11
            width: parent.width - x - controls.width - 14
            anchors.verticalCenter: parent.verticalCenter
            spacing: 3
            Label { width: parent.width; text: menu.player?.trackTitle ?? ""; font.pixelSize: 12 }
            Label { width: parent.width; text: menu.player?.trackArtist || menu.player?.identity || ""; font.pixelSize: 10; color: Theme.faded }
        }
        Row {
            id: controls
            anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
            spacing: 2
            IconButton { code: 0xED48; enabled: menu.player?.canGoPrevious ?? false; onClicked: menu.player.previous() }
            IconButton { code: menu.player?.isPlaying ? 0xED45 : 0xED46; prominent: true; onClicked: menu.player.togglePlaying() }
            IconButton { code: 0xED49; enabled: menu.player?.canGoNext ?? false; onClicked: menu.player.next() }
        }
    }
}
