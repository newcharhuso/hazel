pragma ComponentBehavior: Bound
import QtQuick
import "form"
import Pond.System

Item {
    id: root

    required property var controller
    required property var exitTransition
    property var inputTarget: null
    property string revealText: ""
    property bool showPassword: false
    readonly property bool revealContentVisible: lockDisplay.revealContentVisible
    property alias displayPhase: lockDisplay.displayPhase
    property bool interactive: true
    property bool powerInteractive: interactive
    property bool restartInteractive: false
    property string armedPower: ""
    property int blinks: 2
    property alias blinkColor: theme.blink
    property bool wifiConnected: false
    property date now: new Date()
    property bool hour24: false
    property Component backgroundComponent: Component {
        Wallpaper { theme: theme }
    }
    readonly property Item background: backgroundLoader.item as Item

    signal submitRequested
    signal shutdownRequested
    signal restartRequested

    clip: true

    readonly property real canvasHeight: 1080
    // Uniform scaling keeps the lock centered while wide layouts retain true
    // physical screen edges for the reveal/power controls and footer copy.
    readonly property real layoutScale: Math.min(height / canvasHeight, width / 960)

    onInteractiveChanged: {
        if (!interactive)
            showPassword = false;
    }

    function refocusInput() {
        if (inputTarget)
            inputTarget.forceActiveFocus();
    }

    Theme {
        id: theme
    }

    Item {
        id: canvas
        objectName: "lockCanvas"
        width: root.width / root.layoutScale
        height: root.canvasHeight
        x: 0
        y: (root.height - height * root.layoutScale) / 2
        transform: Scale {
            origin.x: 0
            origin.y: 0
            xScale: root.layoutScale
            yScale: root.layoutScale
        }

        MouseArea {
            anchors.fill: parent
            enabled: root.interactive
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton
            onEntered: root.refocusInput()
            onClicked: root.refocusInput()
        }

        Item {
            id: backdrop
            anchors.fill: parent
            opacity: root.exitTransition.revealedQuadrantCount === 0 ? 1 : 0
            Loader {
                id: backgroundLoader
                objectName: "background"
                anchors.fill: parent
                active: root.backgroundComponent !== null
                sourceComponent: root.backgroundComponent
            }
        }

        Item {
            id: periphery
            objectName: "periphery"
            anchors.fill: parent
            opacity: root.exitTransition.peripheryVisible ? 1 : 0
            visible: opacity > 0

            Behavior on opacity { NumberAnimation { duration: 60 } }

            FontMetrics { id: capsMetrics; font.family: theme.displayFont; font.styleName: theme.own ? "" : "Book"; font.pixelSize: 20 }

            Text {
                renderType: Text.CurveRendering
                objectName: "capsLockCaps"
                visible: CapsLock.active
                x: canvas.width / 2 - 199.5 - width / 2
                y: 433 - (baselineOffset - capsMetrics.capitalHeight)
                text: "CAPS"
                color: theme.onWall
                font.family: theme.displayFont
                font.styleName: theme.own ? "" : "Book"
                font.pixelSize: 20
            }

            Text {
                renderType: Text.CurveRendering
                objectName: "capsLockLock"
                visible: CapsLock.active
                x: canvas.width / 2 + 228 - width
                y: 433 - (baselineOffset - capsMetrics.capitalHeight)
                text: "LOCK"
                color: theme.onWall
                font.family: theme.displayFont
                font.styleName: theme.own ? "" : "Book"
                font.pixelSize: 20
            }

            SideCards {
                objectName: "sideCards"
                anchors.fill: parent
                theme: theme
                backdrop: root.background
                now: root.now
                hour24: root.hour24
                wifiConnected: root.wifiConnected
                showPassword: root.showPassword
                interactive: root.interactive
                powerInteractive: root.powerInteractive
                restartInteractive: root.restartInteractive
                armedPower: root.armedPower
                onRevealClicked: {
                    root.refocusInput();
                    root.showPassword = !root.showPassword;
                }
                onShutdownClicked: {
                    if (root.interactive)
                        root.refocusInput();
                    root.shutdownRequested();
                }
                onRestartClicked: {
                    if (root.interactive)
                        root.refocusInput();
                    root.restartRequested();
                }
            }
        }

        Form {
            id: lockDisplay
            objectName: "lockDisplay"
            anchors.fill: parent
            controller: root.controller
            exitStep: root.exitTransition.exitStep
            theme: theme
            revealText: root.revealText
            showPassword: root.showPassword
            armedPower: root.armedPower
            blinks: root.blinks
            interactive: root.interactive
            onSubmitRequested: root.submitRequested()
        }
    }

    Timer {
        interval: 1000
        repeat: true
        running: true
        onTriggered: root.now = new Date()
    }
}
