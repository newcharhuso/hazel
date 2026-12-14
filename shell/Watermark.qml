import QtQuick
import Quickshell
import Quickshell.Wayland

// "activateLinux": a joke watermark in the bottom right corner of the desktop, like the one an unactivated Windows
// shows, but under windows. Clicks go through it, to the desktop's right-click menu too.
PanelWindow {
    id: root
    anchors { right: true; bottom: true }
    margins { right: 48; bottom: 56 }
    exclusiveZone: 0 // clear of the sidebar, whichever side it is on
    implicitWidth: words.implicitWidth + 2
    implicitHeight: words.implicitHeight + 2
    color: "transparent"
    mask: Region {}
    WlrLayershell.layer: WlrLayer.Bottom // on the desktop, under every window
    WlrLayershell.namespace: "hazel-watermark"

    // White with a faint dark edge, to be read on light and dark pictures alike.
    component Line: Text { font.family: "Noto Sans"; color: "#99ffffff"; style: Text.Raised; styleColor: "#40000000"; renderType: Text.NativeRendering }
    Column {
        id: words
        Line { text: "Activate Linux"; font.pixelSize: 22 }
        Line { text: "Go to Settings to activate Linux."; font.pixelSize: 15 }
    }
}
