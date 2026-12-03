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
    anchors { top: true; left: true }
    margins { top: 10; left: 10 }
    implicitWidth: 360
    implicitHeight: Math.max(1, stack.implicitHeight)
    color: "transparent"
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
                color: Theme.alpha(Theme.surface, 0.9)
                border.color: critical ? Theme.error : Theme.line

                function leave() { Notices.hide(modelData); modelData.expire(); }
                // Seconds, as the sender asked; otherwise six. Urgent ones stay, and pointing at one holds it.
                Timer {
                    interval: card.modelData.expireTimeout > 0 ? card.modelData.expireTimeout * 1000 : 6000
                    running: !card.critical && !area.containsMouse
                    onTriggered: card.leave()
                }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: event => {
                        const action = card.modelData.actions.find(a => a.identifier === "default");
                        if (event.button === Qt.LeftButton && action) action.invoke();
                        Notices.hide(card.modelData);
                        card.modelData.dismiss();
                    }
                }
                ClippingRectangle {
                    id: icon
                    x: 12; y: 12
                    visible: image.status === Image.Ready
                    width: 38; height: 38; radius: 9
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
                        text: card.modelData.body.replace(/<[^>]*>/g, "")
                        wrapMode: Text.Wrap; maximumLineCount: 4
                        font.pixelSize: 12; color: Theme.alpha(Theme.ink, 0.85)
                    }
                    Flow {
                        width: parent.width
                        spacing: 4
                        Repeater {
                            model: card.modelData.actions.filter(a => a.identifier !== "default" && a.text)
                            IconButton {
                                required property var modelData
                                label: modelData.text
                                color: Theme.soft
                                onClicked: { modelData.invoke(); Notices.hide(card.modelData); }
                            }
                        }
                    }
                }
            }
        }
    }
}
