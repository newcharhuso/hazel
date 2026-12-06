// Windowed preview: no session lock, no PAM. Type anything + Enter to see the success animation.
import QtQuick
import Quickshell
import "frontend" as Frontend

ShellRoot {
    Frontend.Controller {
        id: ui
        powerBackend: QtObject { function shutdown() {} function reboot() {} }
        onSubmitRequested: result.restart()
        onSuccessAnimationFinished: Qt.quit()
    }
    Timer { id: result; interval: 600; onTriggered: ui.submittedPower ? ui.powerApproved() : ui.authenticationSucceeded() }
    FloatingWindow {
        title: "hazel-lock-preview"
        implicitWidth: 1280; implicitHeight: 800
        color: "#1a1409"
        Frontend.Screen {
            anchors.fill: parent
            controller: ui
        }
    }
}
