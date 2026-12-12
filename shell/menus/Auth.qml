import QtQuick
import qs.core
import qs.widgets

// The password question for the waiting authorisation request.  Enter answers, Escape refuses.
Menu {
    id: menu
    title: "Authentication required"
    titleCode: 0xED58
    menuWidth: 400

    readonly property var flow: Permission.flow
    readonly property bool asking: flow?.isResponseRequired ?? false
    property bool waiting: false // an answer has been given and not judged yet
    function clear() { waiting = false; field.text = ""; field.forceActiveFocus(); }
    function answer() {
        if (!asking || waiting) return;
        waiting = true;
        flow.submit(field.text);
        field.text = "";
    }
    onFlowChanged: clear()
    onAskingChanged: if (asking) { waiting = false; field.forceActiveFocus(); }
    Component.onCompleted: field.forceActiveFocus()
    Connections {
        target: menu.flow
        ignoreUnknownSignals: true
        function onAuthenticationFailed() { menu.clear(); }
    }

    Label { width: parent.width; text: menu.flow?.message ?? ""; wrapMode: Text.Wrap; maximumLineCount: 5; font.pixelSize: 12 }
    Label { width: parent.width; text: menu.flow?.actionId ?? ""; elide: Text.ElideMiddle; font.pixelSize: 10; color: Theme.faded }
    // Whose password: a choice only where more than one account may answer.
    Flow {
        width: parent.width; spacing: 6
        visible: (menu.flow?.identities?.length ?? 0) > 1
        Repeater {
            model: menu.flow?.identities ?? []
            IconButton {
                required property var modelData
                label: modelData.displayName || modelData.string
                prominent: menu.flow?.selectedIdentity === modelData
                outline: true
                onClicked: { menu.flow.selectedIdentity = modelData; field.forceActiveFocus(); }
            }
        }
    }
    Rectangle {
        width: parent.width; height: 38; radius: Theme.round(10); color: Theme.soft
        TextInput {
            id: field
            x: 12; width: parent.width - 24
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.ink; font.family: Theme.font; font.pixelSize: 13
            clip: true
            echoMode: menu.flow?.responseVisible ? TextInput.Normal : TextInput.Password
            readOnly: menu.waiting
            onAccepted: menu.answer()
            Keys.onEscapePressed: menu.bar.close()
            Label {
                width: parent.width
                visible: field.text === ""
                text: {
                    if (menu.waiting) return "Checking…";
                    const ask = (menu.flow?.inputPrompt ?? "").replace(/:\s*$/, "") || "Password";
                    const who = menu.flow?.identities?.length === 1 ? menu.flow.selectedIdentity : null;
                    return who ? ask + " for " + (who.displayName || who.string) : ask;
                }
                font.pixelSize: 13; color: Theme.faded
            }
        }
    }
    Label {
        width: parent.width
        readonly property string said: menu.flow?.supplementaryMessage ?? ""
        visible: text !== ""
        text: said || (menu.flow?.failed ? "That did not work. Try again." : "")
        color: !said || menu.flow?.supplementaryIsError ? Theme.error : Theme.faded
        wrapMode: Text.Wrap; font.pixelSize: 11
    }
    Item {
        width: parent.width; height: 32
        Label { anchors.verticalCenter: parent.verticalCenter; text: "Enter confirm · Esc cancel"; font.pixelSize: 11; color: Theme.faded }
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 6
            IconButton { label: "Cancel"; onClicked: menu.bar.close() }
            IconButton { label: "Authenticate"; prominent: true; enabled: menu.asking && !menu.waiting; onClicked: menu.answer() }
        }
    }
}
