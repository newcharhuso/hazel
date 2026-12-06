import QtQuick
import "form" as Form

Item {
    id: root

    required property var powerBackend
    property string currentText: ""
    property bool authenticationPending: false
    property bool inputBlocked: false
    property bool active: true
    // Restarting and shutting down take the password too: a power button only chooses what the next one is for.
    property string armedPower: ""     // "restart" or "shutdown" once chosen
    property string submittedPower: "" // what the password being checked was typed for; empty: to unlock
    readonly property bool acceptingInput: active && !authenticationPending && !inputBlocked && grid.acceptingInput
    property alias controller: grid
    property alias exitTransition: exit

    signal submitRequested(string credential)
    signal successAnimationFinished
    signal finished
    signal refocusRequested
    signal inputReset

    function submit() {
        if (!acceptingInput || !currentText.length)
            return;
        const credential = currentText;
        submittedPower = armedPower; // as it was when Enter was pressed, whatever is clicked meanwhile
        authenticationPending = true;
        grid.beginAuthentication(credential.length);
        currentText = "";
        submitRequested(credential);
    }

    function resetInput() {
        currentText = "";
        armedPower = "";
        submittedPower = "";
        grid.reset();
        authenticationPending = false;
        inputReset();
        if (!inputBlocked)
            refocusRequested();
    }

    function authenticationFailed() {
        grid.authenticationFailed();
    }

    function authenticationSucceeded() {
        grid.authenticationSucceeded();
    }

    // The same button again takes the choice back.
    function requestPower(action) {
        if (!active || authenticationPending || inputBlocked || (action !== "shutdown" && action !== "restart"))
            return;
        armedPower = armedPower === action ? "" : action;
        refocusRequested();
    }

    function cancelPower() {
        if (!authenticationPending)
            armedPower = "";
    }

    // Only to be called once the password has been accepted. The screen stays locked.
    function powerApproved() {
        const action = submittedPower;
        resetInput();
        if (action === "shutdown")
            powerBackend.shutdown();
        else if (action === "restart")
            powerBackend.reboot();
    }

    // A choice left alone is forgotten, so that a password typed much later only unlocks.
    Timer {
        id: forget
        interval: 30000
        running: root.armedPower !== "" && !root.authenticationPending
        onTriggered: root.armedPower = ""
    }
    onCurrentTextChanged: if (forget.running) forget.restart()

    Form.AnimationController {
        id: grid
        onSuccessAnimationFinished: root.successAnimationFinished()
        onErrorAnimationFinished: {
            root.authenticationPending = false;
            if (!root.inputBlocked)
                root.refocusRequested();
        }
    }
    ExitTransition {
        id: exit
        animationPaused: true
        onFinished: root.finished()
    }
}
