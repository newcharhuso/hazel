import QtQuick
import "form" as Form

Item {
    id: root

    required property var controller
    property bool showPresentation: true
    property int maximumLength: 32767
    property alias wifiConnected: view.wifiConnected
    property alias hour24: view.hour24
    property alias blinks: view.blinks
    property alias blinkColor: view.blinkColor


    Form.PasswordInput {
        id: input
        inputContext: root.controller
        controller: root.controller.controller
        inputBlocked: !root.controller.acceptingInput
        maximumLength: root.maximumLength
        onSubmitRequested: root.controller.submit()
    }
    Layout {
        id: view
        anchors.fill: parent
        visible: root.showPresentation
        controller: root.controller.controller
        exitTransition: root.controller.exitTransition
        inputTarget: input
        revealText: showPassword || revealContentVisible ? input.text : ""
        interactive: root.controller.acceptingInput
        powerInteractive: root.controller.active && !root.controller.inputBlocked
        restartInteractive: root.controller.active && !root.controller.inputBlocked
        armedPower: root.controller.armedPower
        onSubmitRequested: root.controller.submit()
        onShutdownRequested: root.controller.requestPower("shutdown")
        onRestartRequested: root.controller.requestPower("restart")
    }
    MouseArea {
        anchors.fill: parent
        enabled: !root.showPresentation
        hoverEnabled: true
        acceptedButtons: Qt.NoButton
        onEntered: input.forceActiveFocus()
    }
    Connections {
        target: root.controller
        function onInputReset() { view.showPassword = false; }
        function onRefocusRequested() {
            if (input.enabled)
                input.forceActiveFocus();
        }
    }
}
