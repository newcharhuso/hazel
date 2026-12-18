import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.core
import qs.widgets

// The Alt+Tab window switcher: a strip of the windows, the one used last first. Hyprland's key binds call it through
// IPC (hypr/hazel-shell.lua): Tab steps on, Shift+Tab back, and letting go of Super picks the window. The strip takes
// no keyboard focus (a layer holding it keeps Hyprland from telling the binds about held keys); the mouse works.
Scope {
    id: root

    property bool open: false
    property var entries: []
    property int index: 0
    readonly property bool preview: Config.values.switcherPreview === true // a picture of each window instead of its icon alone
    readonly property bool everywhere: Config.values.switcherAll !== false // false: this workspace's windows only

    // The windows to choose from: by workspace number (the scratchpad after the numbered ones), and in a workspace the
    // most recently used first.
    function rank(id) { return id > 0 ? id : 1e6 - id; }
    function windows() {
        const here = Compositor.monitors.find(m => m.focused)?.activeWorkspace.id;
        return Compositor.clients
            .filter(c => c.mapped && !c.hidden && (everywhere || c.workspace.id === here))
            .sort((a, b) => rank(a.workspace.id) - rank(b.workspace.id)
                || (a.focusHistoryID < 0 ? 1e9 : a.focusHistoryID) - (b.focusHistoryID < 0 ? 1e9 : b.focusHistoryID));
    }
    // dir is 1 for the next window, -1 for the one before. The first step forward goes to the window used before this
    // one, wherever it stands in the list; the first step back, to the one before the current window.
    function step(dir) {
        sticky = false;
        if (!open) {
            entries = windows();
            if (entries.length === 0) return;
            const here = Math.max(0, entries.findIndex(c => c.address === Compositor.active));
            const last = entries.findIndex(c => c.focusHistoryID === 1);
            index = entries.length < 2 ? 0 : dir > 0 ? (last >= 0 ? last : (here + 1) % entries.length) : (here - 1 + entries.length) % entries.length;
            open = true;
        } else {
            index = (index + dir + entries.length) % entries.length;
        }
    }
    function commit() {
        if (!open) return;
        pending = entries[index];
        open = false;
        sticky = false;
        // Hyprland gives focus back to a window as the strip goes, which would undo this if it came first.
        settle.restart();
    }
    property var pending: null
    property double closedAt: 0
    onOpenChanged: if (!open) { closedAt = Date.now(); over = false; sticky = false; }
    Timer {
        id: settle
        interval: 90
        onTriggered: if (root.pending && root.pending.address !== Compositor.active) Compositor.focusWindow(root.pending.address)
    }
    function cancel() { open = false; }
    // Super let go. With the pointer on the strip the choice is being made with the mouse: it stays until a card is
    // clicked, or the pointer leaves it.
    property bool over: false
    property bool sticky: false
    function release() {
        if (!open) return;
        if (over) sticky = true; else commit();
    }
    // The window to take the picture from, by the address hyprctl gives.
    function handle(address) {
        const found = Hyprland.toplevels.values.find(t => t.address === address || "0x" + t.address === address);
        return found?.wayland ?? null;
    }

    LazyLoader {
        active: root.open
        PanelWindow {
            id: panel
            screen: Quickshell.screens.find(s => s.name === Compositor.monitors.find(m => m.focused)?.name) ?? Quickshell.screens[0]
            exclusionMode: ExclusionMode.Ignore
            implicitWidth: screen.width
            implicitHeight: 260
            color: "transparent"
            // Only the strip takes the pointer; the rest of this window lets it through.
            mask: Region { item: strip }
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "hazel-shell"

            Item {
                anchors.fill: parent

                Rectangle {
                    id: strip
                    anchors.centerIn: parent
                    width: Math.min(list.contentWidth + 24, panel.width - 100)
                    height: root.preview ? 196 : 148
                    radius: Theme.radius
                    color: Theme.phantom ? "transparent" : Theme.panel
                    border.color: Theme.phantom ? "transparent" : Theme.line
                    HoverHandler { onHoveredChanged: { root.over = hovered; if (!hovered && root.sticky) root.cancel(); } }
                    layer.enabled: Config.supersample(panel.screen)
                    layer.smooth: true
                    layer.textureSize: Qt.size(width * 2, height * 2)
                    NierPaper { rules: false }
                    Slab { lean: 4; drop: 5; dots: false; fill: Theme.panel }

                    ListView {
                        id: list
                        anchors { fill: parent; margins: 12 }
                        orientation: ListView.Horizontal
                        spacing: 8
                        clip: true
                        model: root.entries
                        currentIndex: root.index
                        onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
                        delegate: Rectangle {
                            id: cell
                            required property var modelData
                            required property int index
                            readonly property bool chosen: index === root.index
                            width: root.preview ? 200 : 132; height: list.height
                            radius: Theme.round(10)
                            color: chosen ? Theme.alpha(Theme.primary, 0.22) : Theme.alpha(Theme.ink, point.hovered ? 0.1 : 0.05)
                            border.width: chosen ? 2 : 1
                            border.color: chosen ? Theme.primary : Theme.alpha(Theme.ink, 0.08)
                            HoverHandler { id: point; onHoveredChanged: if (hovered) root.index = cell.index }
                            TapHandler { onTapped: { root.index = cell.index; root.commit(); } }
                            Column {
                                anchors { fill: parent; margins: 8 }
                                spacing: 6
                                Item {
                                    width: parent.width; height: root.preview ? 104 : 52
                                    // The picture is taken once, as the strip opens; until it comes, or where the
                                    // compositor has none to give (a window on another workspace), the icon stands.
                                    ScreencopyView {
                                        id: shot
                                        anchors.fill: parent
                                        visible: root.preview && hasContent
                                        live: false
                                        captureSource: root.preview ? root.handle(cell.modelData.address) : null
                                        Component.onCompleted: if (captureSource) captureFrame()
                                    }
                                    Image {
                                        anchors.centerIn: parent
                                        width: root.preview && shot.hasContent ? 28 : 52; height: width
                                        sourceSize: Qt.size(104, 104)
                                        source: Apps.icon(cell.modelData.class)
                                        anchors.horizontalCenterOffset: root.preview && shot.hasContent ? (parent.width / 2 - 20) : 0
                                        anchors.verticalCenterOffset: root.preview && shot.hasContent ? (parent.height / 2 - 20) : 0
                                    }
                                }
                                Label { width: parent.width; text: cell.modelData.title || cell.modelData.class; elide: Text.ElideRight; maximumLineCount: 2; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 12 }
                                Label {
                                    width: parent.width
                                    text: cell.modelData.workspace.id < 0 ? "Scratchpad" : "Workspace " + cell.modelData.workspace.id
                                    elide: Text.ElideRight; horizontalAlignment: Text.AlignHCenter; font.pixelSize: 10; color: Theme.faded
                                    visible: root.everywhere
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
