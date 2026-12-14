import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import qs.core
import qs.widgets

// What the Nothing and CMF apps set on their earphones. earbuds.py talks to them while this is open, and everything
// shown here is what they answered: a change appears once they say it has taken.
Menu {
    id: menu
    title: device ? device.name : "Earphones"
    menuWidth: 700 // the control center's size and shape: two columns, the sound on the left
    readonly property int column: Math.floor((width - 14) / 2)

    readonly property var device: (Bluetooth.defaultAdapter?.devices.values ?? [])
        .find(d => d.connected && (menu.bar.earbuds === "" ? Store.nothingDevice(d.name) : d.address === menu.bar.earbuds)) ?? null
    property var now: ({})
    property bool fresh: false // `now` is what the earphones say at this moment, so it can be changed
    property string opened: ""  // the gesture whose choices are showing
    property string armed: ""   // a button that acts on the second click
    property string side: "Left" // whose controls are listed, where there are two
    readonly property var sides: [...new Set((now.gestures ?? []).map(g => g.side))]
    readonly property var switches: [
        ["wear", "In-ear", "Pauses on removal", 0xEBCE], ["latency", "Low latency", "For games", 0xEA38],
        ["personal_anc", "Personal ANC", "Fitted to you", 0xF6D7], ["personal_sound", "Personal sound", "Phone app's profile", 0xF6D7],
        ["super_mic", "Super mic", "", 0xEAF0], ["call_transparency", "Hear yourself", "In calls", 0xEBCE],
        ["walkie_talkie", "Walkie-talkie", "", 0xEAF0], ["long_power", "Long battery", "", 0xEA38], ["leak_guard", "Leak guard", "Less sound out", 0xF1C3]
    ]

    back: () => menu.bar.open("bluetooth", menu.bar.menuCard, null)

    readonly property string address: device?.address ?? ""
    onAddressChanged: {
        // What they said last time, dimmed until they have said it again.
        now = Store.earbudsSeen[address] ?? {};
        fresh = false;
        helper.running = false;
        if (address !== "") helper.running = true;
    }
    Process {
        id: helper
        command: ["/usr/bin/python3", "-I", Quickshell.shellDir + "/earbuds.py", menu.address, menu.device?.name ?? ""]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                try { menu.now = JSON.parse(line); } catch (e) { console.warn("earbuds: " + e); return; }
                menu.fresh = !menu.now.gone;
                if (menu.fresh) Store.earbudsSeen[menu.address] = menu.now;
            }
        }
        onExited: code => { if (code !== 0 && !menu.now.error) menu.now = ({ error: "The earphone helper stopped", gone: true }); }
    }
    function set(what, ...args) { if (helper.running) helper.write(JSON.stringify([what, ...args]) + "\n"); }
    function twice(key, act) {
        if (armed !== key) { armed = key; disarm.restart(); return; }
        armed = "";
        act();
    }
    Timer { id: disarm; interval: 4000; onTriggered: menu.armed = "" }

    // Off, transparency, or cancelling at one of the strengths the model has.
    readonly property var strengths: (now.noiseChoices ?? []).filter(c => c.key !== "off" && c.key !== "transparency")
    readonly property bool cancelling: strengths.some(c => c.key === now.noise)
    // The strength last used, which the earphones report; else the strongest they have.
    readonly property string strength: cancelling ? now.noise
        : (strengths.find(c => c.key === now.strength) ?? strengths.find(c => c.key === "high") ?? strengths[0])?.key ?? ""
    readonly property var noiseModes: [
        { key: "off", label: "Off", code: 0xEE40, on: now.noise === "off" },
        { key: "transparency", label: "Transparency", code: 0xEBCE, on: now.noise === "transparency" },
        { key: strength, label: "ANC", code: 0xF6D7, on: cancelling }
    ].filter(m => (now.noiseChoices ?? []).some(c => c.key === m.key))
    readonly property var eqIcons: ({ "Balanced": 0xEC38, "More bass": 0xECD4, "More treble": 0xEB51, "Voice": 0xEAF0, "Custom": 0xEC38 })

    component Heading: Label { topPadding: 6; font.pixelSize: 11; color: Theme.faded; font.capitalization: Theme.dotted || Theme.own ? Font.AllUppercase : Font.MixedCase; font.letterSpacing: Theme.own ? 1.5 : 0 }
    component Chips: Flow {
        id: chips
        property var model: []   // [{ value, label }]
        property var current
        signal picked(var value)
        width: parent.width
        spacing: 4
        Repeater {
            model: chips.model
            IconButton {
                required property var modelData
                label: modelData.label
                outline: true
                prominent: modelData.value === chips.current
                onClicked: chips.picked(modelData.value)
            }
        }
    }
    // A square switch or choice, three to a row, as the control center's.
    component Choice: Rectangle {
        id: choice
        property int code: 0
        property string title: ""
        property string detail: ""
        property bool on: false
        readonly property color content: on ? Theme.primaryInk : Theme.ink
        signal clicked
        width: Math.floor((menu.column - 12) / 3)
        height: 78
        radius: Theme.round(13)
        color: on ? Theme.primary : Theme.alpha(Theme.ink, area.containsMouse ? 0.13 : 0.07)
        border.width: 1
        border.color: Theme.alpha(Theme.ink, 0.1)
        Behavior on color { ColorAnimation { duration: 130 } }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: choice.clicked() }
        Glyph { x: 10; y: 10; code: Math.max(choice.code, 32); size: 18; color: choice.content }
        Column {
            x: 8
            width: parent.width - 11
            anchors { bottom: parent.bottom; bottomMargin: 7 }
            Label { width: parent.width; text: choice.title; font.pixelSize: 11; color: choice.content }
            Label { width: parent.width; visible: text !== ""; text: choice.detail; font.pixelSize: 9; color: Theme.alpha(choice.content, 0.72) }
        }
    }
    // A gain from -6 to 6 dB, sent once the dragging stops.
    component Gain: Row {
        id: gain
        property string caption: ""
        property int value: 0
        property var pending: null
        readonly property int shown: pending ?? value
        signal dragged(int value)
        width: parent.width
        spacing: 8
        onValueChanged: pending = null
        Label { width: 52; anchors.verticalCenter: parent.verticalCenter; text: gain.caption; font.pixelSize: 11 }
        Level {
            width: parent.width - 52 - 34 - 16
            anchors.verticalCenter: parent.verticalCenter
            adjustable: true
            value: (gain.shown + 6) / 12
            onMoved: v => { gain.pending = Math.round(v * 12) - 6; send.restart(); }
        }
        Label { width: 34; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignRight; text: (gain.shown > 0 ? "+" : "") + gain.shown; font.pixelSize: 11 }
        Timer { id: send; interval: 350; onTriggered: { if (gain.pending !== null) gain.dragged(gain.pending); } }
    }

    Label {
        visible: text !== ""
        width: parent.width
        wrapMode: Text.Wrap
        font.pixelSize: 12
        color: menu.now.error ? Theme.error : Theme.faded
        text: !menu.device ? "Connect the earphones first" : menu.now.error ?? ""
    }
    IconButton {
        visible: menu.now.gone === true
        outline: true
        code: 0xEB13
        label: "Try again"
        onClicked: { menu.now = {}; menu.fresh = false; helper.running = false; helper.running = true; }
    }

    Row {
        width: parent.width
        spacing: 14
        visible: menu.now.model !== undefined && !menu.now.gone && menu.device !== null
        enabled: menu.fresh
        opacity: menu.fresh ? 1 : 0.55
        Behavior on opacity { NumberAnimation { duration: 140 } }

        // How it sounds.
        Column {
            width: menu.column
            spacing: 6

            Row {
                id: cells
                width: parent.width
                spacing: 6
                readonly property var list: menu.now.battery ?? []
                Repeater {
                    model: cells.list
                    Rectangle {
                        required property var modelData
                        width: (cells.width - (cells.list.length - 1) * cells.spacing) / cells.list.length
                        height: 66
                        radius: Theme.round(13)
                        color: Theme.alpha(Theme.ink, 0.07)
                        Column {
                            anchors.centerIn: parent
                            width: parent.width - 18
                            spacing: 4
                            Label { width: parent.width; text: modelData.part + (modelData.charging ? " · charging" : ""); font.pixelSize: 10; color: Theme.faded }
                            Label { text: modelData.percent + "%"; font.pixelSize: 18; font.family: Theme.display }
                            Level { width: parent.width; value: modelData.percent / 100 }
                        }
                    }
                }
            }

            Heading { text: "Noise control"; visible: noise.visible }
            Flow {
                id: noise
                visible: (menu.now.noiseChoices ?? []).length > 0 && menu.now.noise !== undefined
                width: parent.width
                spacing: 6
                Repeater {
                    model: menu.noiseModes
                    Choice {
                        required property var modelData
                        code: modelData.code
                        title: modelData.label
                        detail: modelData.label === "ANC" && on ? menu.strengths.find(c => c.key === menu.now.noise)?.label ?? "" : ""
                        on: modelData.on
                        onClicked: menu.set("noise", modelData.key)
                    }
                }
            }
            Chips {
                visible: menu.cancelling && menu.strengths.length > 1
                model: menu.strengths.map(c => ({ value: c.key, label: c.label }))
                current: menu.now.noise
                onPicked: v => menu.set("noise", v)
            }

            Heading { text: "Equaliser"; visible: menu.now.eq !== undefined }
            Flow {
                width: parent.width
                spacing: 6
                Repeater {
                    model: menu.now.eq === undefined ? [] : menu.now.eqChoices
                    Choice {
                        required property var modelData
                        code: menu.eqIcons[modelData.label] ?? 0xEAFC
                        title: modelData.label
                        on: !menu.now.advanced && menu.now.eq === modelData.value
                        onClicked: { if (menu.now.advanced) menu.set("advanced", false); menu.set("eq", modelData.value); }
                    }
                }
                Choice {
                    visible: menu.now.advanced !== undefined
                    code: 0xEC38
                    title: "Advanced"
                    detail: "8 bands"
                    on: menu.now.advanced === true
                    onClicked: menu.set("advanced", !on)
                }
                Choice {
                    visible: menu.now.bass !== undefined
                    code: 0xEABD
                    title: "Bass boost"
                    detail: on ? "Level " + menu.now.bass.level : "Off"
                    on: menu.now.bass?.on === true
                    onClicked: menu.set("bass", !on, menu.now.bass.level)
                }
            }
            Chips {
                visible: menu.now.bass?.on === true
                model: Array.from({ length: menu.now.bassLevels ?? 0 }, (_, i) => ({ value: i + 1, label: "Boost " + (i + 1) }))
                current: menu.now.bass?.level
                onPicked: v => menu.set("bass", true, v)
            }
            Column {
                width: parent.width
                visible: menu.now.eq === menu.now.customValue && !menu.now.advanced && menu.now.custom !== undefined
                Repeater {
                    model: ["Bass", "Mid", "Treble"]
                    Gain {
                        required property string modelData
                        required property int index
                        caption: modelData
                        value: menu.now.custom?.[index] ?? 0
                        onDragged: v => menu.set("custom", [0, 1, 2].map(i => i === index ? v : menu.now.custom[i]))
                    }
                }
            }
            Column {
                width: parent.width
                visible: menu.now.advanced === true
                Repeater {
                    // By count, so that a new reading does not rebuild the slider under the pointer.
                    model: (menu.now.bands ?? []).length
                    Gain {
                        required property int index
                        readonly property int hz: menu.now.bands?.[index]?.frequency ?? 0
                        caption: hz >= 1000 ? (hz / 1000).toFixed(1) + " kHz" : hz + " Hz"
                        value: menu.now.bands?.[index]?.gain ?? 0
                        onDragged: v => menu.set("band", index, v)
                    }
                }
            }

            Heading { text: "Spatial audio"; visible: menu.now.spatial !== undefined }
            Chips {
                visible: menu.now.spatial !== undefined
                model: (menu.now.spatialChoices ?? []).map(l => ({ value: l, label: l }))
                current: menu.now.spatial
                onPicked: v => menu.set("spatial", v)
            }
        }

        // How it behaves.
        Column {
            width: menu.column
            spacing: 6

            Flow {
                width: parent.width
                spacing: 6
                Repeater {
                    model: menu.switches.filter(s => menu.now[s[0]] !== undefined)
                    Choice {
                        required property var modelData
                        code: modelData[3]
                        title: modelData[1]
                        detail: modelData[2] || (on ? "On" : "Off")
                        on: menu.now[modelData[0]] === true
                        onClicked: menu.set(modelData[0], !on)
                    }
                }
                Choice {
                    visible: menu.now.dual !== undefined
                    code: 0xEB87
                    title: "Dual connection"
                    detail: on ? "On" : "Off"
                    on: menu.now.dual === true
                    onClicked: menu.set("dual", !on)
                }
            }
            Repeater {
                model: menu.now.dual ? menu.now.devices ?? [] : []
                Entry {
                    required property var modelData
                    code: modelData.connected ? 0xEA37 : 0xECEB
                    title: modelData.name || modelData.address
                    readonly property bool waiting: menu.now.pending === modelData.address
                    detail: modelData.here ? "This computer" : waiting ? (modelData.connected ? "Disconnecting…" : "Connecting…")
                        : modelData.connected ? (menu.armed === modelData.address ? "Click again to disconnect" : "Connected · click to disconnect")
                        : menu.armed === modelData.address ? "Click again to connect" : "Click to connect"
                    selected: modelData.connected
                    clickable: !modelData.here && !menu.now.pending
                    onClicked: menu.twice(modelData.address, () => menu.set("connect", modelData.address, !modelData.connected))
                }
            }

            Heading { text: "Audio quality"; visible: menu.now.codec !== undefined }
            Chips {
                visible: menu.now.codec !== undefined
                model: (menu.now.codecChoices ?? []).map(c => ({ value: c.value, label: menu.armed === "codec" + c.value ? c.label + ": click again" : c.label }))
                current: menu.now.codec
                onPicked: v => { if (v !== menu.now.codec) menu.twice("codec" + v, () => menu.set("codec", v)); }
            }
            Label { visible: menu.now.codec !== undefined; width: parent.width; wrapMode: Text.Wrap; font.pixelSize: 10; color: Theme.faded; text: "Changing it restarts the earphones." }

            Heading { text: "Controls"; visible: (menu.now.gestures ?? []).length > 0 }
            Chips {
                visible: menu.sides.length > 1
                model: menu.sides.map(s => ({ value: s, label: s + " earbud" }))
                current: menu.side
                onPicked: v => { menu.side = v; menu.opened = ""; }
            }
            Grid {
                id: gestures
                width: parent.width
                columns: 2
                spacing: 6
                readonly property var list: (menu.now.gestures ?? []).filter(g => menu.sides.length < 2 || g.side === menu.side)
                Repeater {
                    model: gestures.list
                    Entry {
                        required property var modelData
                        readonly property string key: modelData.key.join(".")
                        width: (gestures.width - gestures.spacing) / 2
                        title: modelData.label
                        detail: modelData.value
                        selected: menu.opened === key
                        onClicked: menu.opened = selected ? "" : key
                    }
                }
            }
            // The choices of the gesture that was clicked, under all of them.
            Chips {
                readonly property var picked: gestures.list.find(g => g.key.join(".") === menu.opened) ?? null
                visible: picked !== null
                model: (picked?.options ?? []).map(o => ({ value: o.action, label: o.label }))
                current: picked?.action
                onPicked: v => menu.set("gesture", picked.key, v)
            }

            Heading { text: "Find · plays a loud tone" }
            Flow {
                id: find
                width: parent.width
                spacing: 4
                property string ringing: "-"
                Repeater {
                    model: menu.now.shape === "one" || menu.now.model === "Ear (1)" ? [""] : ["Left", "Right"]
                    IconButton {
                        required property string modelData
                        readonly property bool on: find.ringing === modelData
                        outline: true
                        prominent: on
                        code: 0xED07
                        label: on ? "Stop" : menu.armed === "ring" + modelData ? "Click again" : "Ring" + (modelData ? " " + modelData.toLowerCase() : "")
                        onClicked: {
                            if (on) { find.ringing = "-"; menu.set("ring", modelData, false); }
                            else menu.twice("ring" + modelData, () => { find.ringing = modelData; menu.set("ring", modelData, true); });
                        }
                    }
                }
                IconButton {
                    visible: menu.now.fitTest === true
                    outline: true
                    label: "Fit test"
                    onClicked: menu.set("fit")
                }
            }
            Label { visible: menu.now.fit !== undefined; width: parent.width; wrapMode: Text.Wrap; font.pixelSize: 11; text: menu.now.fit ?? "" }

            Heading { text: "Case light"; visible: menu.now.led !== undefined }
            Row {
                visible: menu.now.led !== undefined
                spacing: 6
                Repeater {
                    model: ["#ffffff", "#ff0000", "#ff8800", "#ffee00", "#00ff44", "#00ddff", "#3355ff", "#bb33ff", "#000000"]
                    Rectangle {
                        required property string modelData
                        width: 24; height: 24; radius: 12
                        color: modelData
                        border.width: (menu.now.led ?? [])[0] === modelData ? 3 : 1
                        border.color: (menu.now.led ?? [])[0] === modelData ? Theme.primary : Theme.alpha(Theme.ink, 0.4)
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: menu.set("led", parent.modelData) }
                    }
                }
            }

            Label { visible: menu.now.firmware !== undefined; topPadding: 6; font.pixelSize: 10; color: Theme.faded; text: (menu.now.model ?? "") + " · firmware " + (menu.now.firmware ?? "") }
        }
    }
}
