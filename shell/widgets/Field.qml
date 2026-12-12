import QtQuick
import qs.core

// One line of text, handed over with Enter.
Rectangle {
    id: field

    property string hint: ""
    property alias text: input.text // as it is being typed
    property bool secret: false // a password: hidden, and spaces count
    signal entered(string text)
    signal abandoned
    function grab() { input.forceActiveFocus(); }
    function clear() { input.text = ""; }
    width: parent ? parent.width : 0
    height: 34
    radius: Theme.round(10)
    color: Theme.soft

    // The whole line takes the click, not only the text in it.
    MouseArea { anchors.fill: parent; cursorShape: Qt.IBeamCursor; onClicked: field.grab() }
    TextInput {
        id: input
        x: 11; width: parent.width - 22
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.ink; font.family: Theme.font; font.pixelSize: 12
        clip: true
        echoMode: field.secret ? TextInput.Password : TextInput.Normal
        onAccepted: { const given = field.secret ? text : text.trim(); if (given) { field.entered(given); text = ""; } }
        Keys.onEscapePressed: { text = ""; focus = false; field.abandoned(); }
        Label { width: parent.width; visible: input.text === ""; text: field.hint; font.pixelSize: 12; color: Theme.faded }
    }
}
