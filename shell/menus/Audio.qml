import QtQuick
import Quickshell.Services.Pipewire
import qs.core
import qs.widgets

Menu {
    id: menu
    title: "Sound"
    readonly property var nodes: Pipewire.nodes.values
    readonly property var outputs: nodes.filter(n => n.audio && n.isSink && !n.isStream)
    readonly property var inputs: nodes.filter(n => n.audio && !n.isSink && !n.isStream)
    readonly property var streams: nodes.filter(n => n.audio && n.isSink && n.isStream)
    PwObjectTracker { objects: menu.outputs.concat(menu.inputs, menu.streams) }

    function name(n) { return n.properties["application.name"] || n.description || n.nickname || n.name; }

    component Volume: Column {
        id: volume
        property var node: null
        property string caption: ""
        property int code: 0xEB51
        width: parent.width
        spacing: 2
        Label { width: parent.width; text: volume.caption; font.pixelSize: 11; color: Theme.faded }
        Row {
            width: parent.width
            spacing: 8
            IconButton {
                code: volume.node?.audio?.muted ? 0xF1C3 : volume.code
                onClicked: if (volume.node?.audio) volume.node.audio.muted = !volume.node.audio.muted
            }
            Level {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 28 - 40 - 16
                adjustable: true
                value: volume.node?.audio?.volume ?? 0
                onMoved: v => { if (volume.node?.audio) volume.node.audio.volume = v; }
            }
            Label { anchors.verticalCenter: parent.verticalCenter; width: 40; horizontalAlignment: Text.AlignRight; text: Math.round((volume.node?.audio?.volume ?? 0) * 100) + "%"; font.pixelSize: 11 }
        }
    }
    component Heading: Label { topPadding: 6; font.pixelSize: 11; color: Theme.faded; font.capitalization: Theme.dotted || Theme.own ? Font.AllUppercase : Font.MixedCase; font.letterSpacing: Theme.own ? 1.5 : 0 }

    Volume { node: Pipewire.defaultAudioSink; caption: "Output" }
    Volume { node: Pipewire.defaultAudioSource; caption: "Microphone"; code: 0xEAF0 }
    Repeater {
        model: menu.streams
        Volume { required property var modelData; node: modelData; caption: menu.name(modelData); code: 0xEAFC }
    }
    Heading { text: "Play on"; visible: menu.outputs.length > 1 }
    Repeater {
        model: menu.outputs.length > 1 ? menu.outputs : []
        Entry {
            required property var modelData
            code: 0xEB51
            title: menu.name(modelData)
            selected: Pipewire.defaultAudioSink === modelData
            onClicked: Pipewire.preferredDefaultAudioSink = modelData
        }
    }
    Heading { text: "Record from"; visible: menu.inputs.length > 1 }
    Repeater {
        model: menu.inputs.length > 1 ? menu.inputs : []
        Entry {
            required property var modelData
            code: 0xEAF0
            title: menu.name(modelData)
            selected: Pipewire.defaultAudioSource === modelData
            onClicked: Pipewire.preferredDefaultAudioSource = modelData
        }
    }
}
