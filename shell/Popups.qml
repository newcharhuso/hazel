import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import Quickshell.Services.Notifications
import qs.core
import qs.widgets

// Incoming notifications, beside the sidebar of the monitor in use.
PanelWindow {
    id: root

    screen: Quickshell.screens.find(s => s.name === (Quickshell.env("HAZEL_MONITOR") || Hyprland.focusedMonitor?.name)) ?? Quickshell.screens[0]
    visible: Notices.popups.length > 0
    // "popups": "left" or "right"; otherwise on the sidebar's side.
    readonly property bool right: Config.values.popups === "right" || (Config.values.popups !== "left" && Config.values.side === "right")
    anchors { top: true; left: !root.right; right: root.right }
    margins { top: 10; left: 10; right: 10 }
    implicitWidth: 360
    implicitHeight: Math.max(1, stack.implicitHeight)
    color: "transparent"
    // The popup being answered takes the keyboard until it is sent, dropped with Escape, or left by a click
    // elsewhere. The grab waits for the surface to have taken its new keyboard mode.
    property var answered: null
    readonly property bool answering: answered !== null && Notices.popups.includes(answered)
    onAnsweringChanged: {
        if (answering) grabbing.restart();
        else { grabbing.stop(); grab.active = false; }
    }
    HyprlandFocusGrab { id: grab; windows: [root]; onCleared: root.answered = null }
    Timer { id: grabbing; interval: 120; onTriggered: grab.active = root.answering }
    WlrLayershell.keyboardFocus: answering ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "hazel-shell"

    Column {
        id: stack
        width: parent.width
        spacing: 8
        layer.enabled: Config.supersample(root.screen) && height > 0
        layer.smooth: true
        layer.textureSize: Qt.size(width * 2, height * 2)
        Repeater {
            model: ScriptModel { values: Notices.popups }
            Rectangle {
                id: card
                required property var modelData
                readonly property bool critical: modelData.urgency === NotificationUrgency.Critical
                readonly property string picture: {
                    const image = modelData.image || modelData.appIcon;
                    if (!image) return "";
                    return image.startsWith("/") ? "file://" + image : image.includes(":") ? image : Quickshell.iconPath(image, true);
                }
                width: stack.width
                height: body.implicitHeight + 22
                radius: Theme.radius
                color: Theme.phantom ? "transparent" : Theme.veil(0.2)
                border.color: Theme.phantom ? "transparent" : critical ? Theme.error : Theme.line
                NierPaper { rules: false }
                Slab { lean: 4; drop: 5; fill: Theme.veil(0.2); edge: card.critical ? Theme.error : Theme.ink }
                // Phantom: a new one punches in, large and tilted, and settles.
                Component.onCompleted: if (Theme.phantom) punch.start(); else if (Theme.nier) unfold.start()
                // NieR: a new one unfolds from a thin line across its middle.
                transform: Scale { id: opening; origin.y: card.height / 2; yScale: 1 }
                NumberAnimation { id: unfold; target: opening; property: "yScale"; from: 0.03; to: 1; duration: 200; easing.type: Easing.OutCubic }
                ParallelAnimation {
                    id: punch
                    NumberAnimation { target: card; property: "scale"; from: 1.25; to: 1; duration: 260; easing.type: Easing.OutBack; easing.overshoot: 2.2 }
                    NumberAnimation { target: card; property: "rotation"; from: -9; to: 0; duration: 260; easing.type: Easing.OutBack; easing.overshoot: 2.2 }
                    NumberAnimation { target: card; property: "opacity"; from: 0; to: 1; duration: 90 }
                }

                function leave() {
                    const note = modelData, keep = Notices.offers(note);
                    Notices.hide(note);
                    if (!keep) note.expire();
                }
                // As long as the sender asked, in milliseconds; otherwise six seconds. Urgent ones stay, and
                // pointing at one holds it.
                Timer {
                    interval: card.modelData.expireTimeout > 0 ? card.modelData.expireTimeout : 6000
                    running: !card.critical && !pointed.hovered && !(root.answering && root.answered === card.modelData)
                    onTriggered: card.leave()
                }
                HoverHandler { id: pointed }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: event => {
                        const note = card.modelData, action = Notices.opener(note);
                        Notices.hide(note);
                        // Opening it ends it unless the sender keeps it; either way there is nothing to dismiss twice.
                        if (event.button === Qt.LeftButton && action) action.invoke();
                        else note.dismiss();
                    }
                }
                ClippingRectangle {
                    id: icon
                    x: 12; y: 12
                    visible: image.status === Image.Ready
                    width: 38; height: 38; radius: Theme.round(9)
                    color: "transparent"
                    Image { id: image; anchors.fill: parent; source: card.picture; sourceSize: Qt.size(96, 96); fillMode: Image.PreserveAspectCrop; asynchronous: true }
                }
                Column {
                    id: body
                    x: icon.visible ? 60 : 14
                    y: 11
                    width: card.width - x - 14
                    spacing: 3
                    Label { width: parent.width; text: card.modelData.appName; font.pixelSize: 11; color: Theme.faded }
                    Label { width: parent.width; text: card.modelData.summary; wrapMode: Text.Wrap; maximumLineCount: 2 }
                    Label {
                        width: parent.width
                        visible: text !== ""
                        text: Notices.plain(card.modelData.body)
                        wrapMode: Text.Wrap; maximumLineCount: 4
                        font.pixelSize: 12; color: Theme.alpha(Theme.ink, 0.85)
                    }
                    NoticeActions {
                        width: parent.width
                        note: card.modelData
                        replying: root.answering && root.answered === card.modelData
                        onReplyAsked: root.answered = card.modelData
                        onReplyDropped: root.answered = null
                        onActed: { root.answered = null; Notices.hide(card.modelData); }
                    }
                }
            }
        }
    }
}
