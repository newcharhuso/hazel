import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.core
import qs.widgets

// One desktop widget, above the wallpaper and under every window. The surface covers the free part of the
// screen so the widget can be dragged smoothly, and otherwise takes the pointer only where the widget is.
PanelWindow {
    id: root

    required property string uid
    readonly property var entry: Desk.find(uid)
    // On its own screen, or on the first one while that is unplugged.
    screen: Quickshell.screens.find(s => s.name === entry?.screen) ?? Quickshell.screens[0]

    // A widget may hide itself, as the phone's does with no phone. All of them make way for a tiled window, as the
    // sidebar does, or their edges would show in the gaps around it. One being typed in stays until that ends.
    visible: (card.item?.present ?? true) && (typing || !Compositor.tiled(root.screen?.name))
    anchors { top: true; bottom: true; left: true; right: true }
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "hazel-widget"
    // The keyboard only while something is being typed or chosen; a click elsewhere ends that. As for the
    // sidebar's menus, the grab waits for the surface to have taken its new keyboard mode.
    readonly property bool typing: card.item?.editing ?? false
    WlrLayershell.keyboardFocus: typing ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    HyprlandFocusGrab { id: grab; windows: [root]; onCleared: card.item?.leave() }
    Timer { id: grabbing; interval: 120; onTriggered: grab.active = root.typing }
    onTypingChanged: { if (typing) grabbing.restart(); else { grabbing.stop(); grab.active = false; } }
    // While it is being moved or resized the whole surface takes the pointer, so that getting ahead of the
    // card does not let go of it.
    readonly property var held: card.item
    mask: Region {
        x: !root.held || root.held.busy ? 0 : root.held.x - root.held.reach
        y: !root.held || root.held.busy ? 0 : root.held.y - root.held.reach
        width: !root.held ? 0 : root.held.busy ? root.width : root.held.width + 2 * root.held.reach
        height: !root.held ? 0 : root.held.busy ? root.height : root.held.height + 2 * root.held.reach
    }

    Item {
        id: area
        anchors.fill: parent
        onWidthChanged: root.settle()
        onHeightChanged: root.settle()
        Loader {
            id: card
            sourceComponent: root.entry?.kind === "table" ? table : root.entry?.kind === "note" ? sticky : root.entry?.kind === "gsheet" ? sheets : root.entry?.kind === "phone" ? handset : null
            onLoaded: root.settle()
        }
    }
    // The card is positioned within the area, not within its loader.
    function settle() { if (card.item && entry) card.item.place(entry.x, entry.y, entry.w, entry.h); }

    Component {
        id: sticky
        NoteWidget {
            parent: area
            file: root.entry?.file ?? ""
            zoom: root.entry?.zoom ?? 1
            writeAtOnce: Desk.fresh === root.uid
            Component.onCompleted: if (writeAtOnce) Desk.fresh = ""
            onMoved: file => Desk.change(root.uid, { file: file })
            onPickAnother: Desk.choose("note", file => Desk.change(root.uid, { file: file }))
            onZoomed: zoom => Desk.change(root.uid, { zoom: zoom })
            onPlaced: (x, y, w, h) => Desk.change(root.uid, { x: x, y: y, w: w, h: h })
            onDiscarded: Desk.remove(root.uid)
        }
    }
    Component {
        id: handset
        PhoneWidget {
            parent: area
            onPlaced: (x, y, w, h) => Desk.change(root.uid, { x: x, y: y, w: w, h: h })
            onClosed: Desk.remove(root.uid)
        }
    }
    Component {
        id: sheets
        SheetPicker {
            parent: area
            onChosen: id => {
                Desk.change(root.uid, { kind: "table", file: "gsheet:" + id, sheet: "", w: Math.max(root.entry.w, 560) });
                root.settle();
            }
            onPlaced: (x, y, w, h) => Desk.change(root.uid, { x: x, y: y, w: w, h: h })
            onClosed: Desk.remove(root.uid)
        }
    }
    Component {
        id: table
        TableWidget {
            parent: area
            file: root.entry?.file ?? ""
            zoom: root.entry?.zoom ?? 1
            sheet: root.entry?.sheet ?? ""
            onSheetPicked: name => Desk.change(root.uid, { sheet: name })
            onPlaced: (x, y, w, h) => Desk.change(root.uid, { x: x, y: y, w: w, h: h })
            onZoomed: zoom => Desk.change(root.uid, { zoom: zoom })
            // For a Google Sheet, back to the list of those shared.
            onPickAnother: {
                if (remote) Desk.change(root.uid, { kind: "gsheet", file: "", sheet: "" });
                else Desk.choose("table", file => Desk.change(root.uid, { file: file, sheet: "" }));
            }
            onClosed: Desk.remove(root.uid)
        }
    }
}
