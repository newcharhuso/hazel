import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.core
import qs.widgets
import qs.cards
import qs.menus
import "Outline.js" as Outline

// One monitor's sidebar. The bar and its open menu are a single surface, so the menu really is part of the
// bar: one path, drawn once.
PanelWindow {
    id: bar

    property bool preview: false
    readonly property string output: screen.name
    readonly property bool compact: Compositor.tiled(output)
    readonly property real k: Config.scale[output] ?? Math.max(0.85, Math.min(screen.height / 1200, 1.35))
    readonly property int targetSide: compact ? 52 : 216
    property real side: targetSide
    Behavior on side { NumberAnimation { duration: 360; easing.type: Easing.OutBack; easing.overshoot: 0.7 } }

    // The open menu: its kind ("" when closed), the card it grows from and the button that opened it.
    property string menuKind: ""
    property Item menuCard: null
    property Item menuSpot: null
    property var menuArg: null
    property bool byKey: false // opened by a key binding: it gets the keyboard
    property real openness: 0
    property var spots: []

    // Room for the widest menu beside the full bar; only the painted parts take input.
    readonly property int reach: 730
    anchors { top: true; bottom: true; left: true }
    margins.left: preview ? 236 : 0
    implicitWidth: Math.min((10 + 216 + reach) * k, screen.width - margins.left)
    color: "transparent"
    exclusionMode: preview ? ExclusionMode.Ignore : ExclusionMode.Normal
    exclusiveZone: preview ? 0 : (10 + targetSide) * k
    WlrLayershell.namespace: "hazel-shell"
    // Under floating and fullscreen windows, except while a menu is open.
    WlrLayershell.layer: menuCard || preview ? WlrLayer.Overlay : WlrLayer.Bottom
    WlrLayershell.keyboardFocus: menuKind === "" ? WlrKeyboardFocus.None
        : byKey || menuKind === "auth" || menuKind === "approve" || menuKind === "launcher" || menuKind === "dockadd" || menuKind === "clipboard" ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.OnDemand
    IdleInhibitor { window: bar; enabled: Idle.caffeine }
    mask: Region {
        width: bar.menuCard ? bar.width : (10 + bar.side) * bar.k
        height: bar.height
    }

    // A click elsewhere closes the menu. The grab waits until the surface has taken its new layer and
    // keyboard mode; asked for any sooner, the compositor drops it at once.
    HyprlandFocusGrab { id: grab; windows: [bar]; onCleared: bar.close() }
    Timer { id: grabbing; interval: 120; onTriggered: grab.active = bar.menuKind !== "" && !bar.preview }

    function cardOf(item) {
        while (item && item.hosted === undefined) item = item.parent;
        return item;
    }
    function register(kind, item) { spots.push({ kind: kind, item: item }); }
    // Opened by key or command: grow from the button for that menu if it is on screen, else from the controls.
    // A password request and the control center grow from the middle of the bar, wherever that is in this view.
    function middle() { return compact ? pill : weather.visible ? weather : load.visible ? load : controls; }
    function openKind(kind) {
        if (kind === "auth") {
            if (Permission.flow) open(kind, middle(), null);
            return;
        }
        // The control center, asked for from the keyboard or a command, is pulled out of the middle too.
        if (kind === "control") {
            open(kind, middle(), null);
            byKey = menuKind !== "";
            return;
        }
        const from = kind === "approve" ? "downloads" : kind;
        const found = spots.find(s => s.kind === from && s.item.visible && cardOf(s.item)?.visible);
        open(kind, found ? found.item : controls, null);
        byKey = menuKind !== "";
    }
    function open(kind, item, arg) {
        // A password request stays until it is answered or refused; nothing else takes its place.
        if (menuKind === "auth" && Permission.flow && kind !== "auth") return;
        if (menuKind === kind && menuArg === arg) { close(); return; }
        // Nor does a click elsewhere dismiss it.
        if (kind === "auth") { grabbing.stop(); grab.active = false; }
        const card = cardOf(item);
        hint(null, []);
        closing.stop();
        if (card !== menuCard) openness = 0;
        byKey = false;
        menuArg = arg;
        menuCard = card;
        menuSpot = item === card ? null : item;
        menuKind = kind;
        menu.kind = kind;
        // In the narrow bar the dock is one tall card: its menu comes out of the icon that was clicked.
        geometry.fromIcon = compact && kind === "dock" && menuSpot !== null;
        geometry.update();
        geometry.settle();
        opening.restart();
        if (kind !== "auth") grabbing.restart();
    }
    function show(kind) { if (menuKind !== kind) openKind(kind); }
    // Closing the password request refuses it.
    function close() {
        if (menuKind === "") return;
        if (menuKind === "auth") Permission.refuse();
        menuKind = "";
        grabbing.stop();
        grab.active = false;
        opening.stop();
        closing.restart();
    }
    onCompactChanged: {
        if (menuKind !== "auth") close();
        else Qt.callLater(() => { if (bar.menuKind === "auth") { bar.menuCard = bar.middle(); geometry.update(); } });
    }

    NumberAnimation { id: opening; target: bar; property: "openness"; to: 1; duration: 320; easing.type: Easing.OutBack; easing.overshoot: 0.8 }
    NumberAnimation {
        id: closing
        target: bar; property: "openness"; to: 0; duration: 200; easing.type: Easing.InCubic
        onFinished: { bar.menuCard = null; bar.menuSpot = null; menu.kind = ""; }
    }

    // A tooltip beside the bar: [title, line, line…].
    property Item hinted: null
    property var hintLines: []
    function hint(item, lines) {
        if (item && lines.length && !menuCard) { hinted = item; hintLines = lines; }
        else if (!item || item !== hinted) { hinted = null; }
    }
    PopupWindow {
        id: tooltip
        anchor.window: bar
        anchor.rect.x: (10 + bar.side + 8) * bar.k
        anchor.rect.y: bar.hinted ? bar.hinted.mapToItem(null, 0, bar.hinted.height / 2).y - implicitHeight / 2 : 0
        visible: bar.hinted !== null
        implicitWidth: tipColumn.width + 24
        implicitHeight: tipColumn.height + 18
        color: "transparent"
        Rectangle {
            anchors.fill: parent
            layer.enabled: Config.supersample(bar.screen)
            layer.smooth: true
            layer.textureSize: Qt.size(width * 2, height * 2)
            radius: 12
            color: Theme.veil(0.27)
            border.color: Theme.line
            Column {
                id: tipColumn
                x: 12; y: 9
                spacing: 3
                Repeater {
                    model: bar.hintLines
                    Label {
                        required property string modelData
                        required property int index
                        text: modelData
                        width: Math.min(implicitWidth, 300)
                        font.pixelSize: index === 0 ? 12 : 11
                        color: index === 0 ? Theme.ink : Theme.faded
                    }
                }
            }
        }
    }

    Item {
        id: root
        width: bar.width / bar.k
        height: bar.height / bar.k
        scale: bar.k
        transformOrigin: Item.TopLeft
        layer.enabled: Config.supersample(bar.screen)
        layer.smooth: true
        layer.textureSize: Qt.size(bar.width * 2, bar.height * 2)
        focus: true
        Keys.onEscapePressed: bar.close()

        MouseArea { anchors.fill: parent; enabled: bar.menuCard !== null && bar.menuKind !== "auth"; onClicked: bar.close() }

        // ---- the open menu's surface, under the cards' contents
        QtObject {
            id: geometry
            property real top: 0
            property real bottom: 0
            property real height: 0
            property bool easing: false
            property bool fromIcon: false
            property real iconTop: 0
            property real iconBottom: 0
            Behavior on height { enabled: geometry.easing; NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
            readonly property real edge: 10 + bar.side
            readonly property real width: Math.min(menu.menuWidth, root.width - edge - 10)
            readonly property real wanted: Math.min(Math.max(menu.wanted, fromIcon ? 0 : bottom - top + 40, 120), root.height - 20)
            readonly property real middle: fromIcon ? (iconTop + iconBottom) / 2 : (top + bottom) / 2
            readonly property real y: Math.max(10, Math.min(middle - height / 2, root.height - 10 - height))
            readonly property bool joinedTop: top - y < 20
            readonly property bool joinedBottom: y + height - bottom < 20
            readonly property real g: Math.max(0, bar.openness)
            // The panel unfolds from the card, or from the icon.
            readonly property real panelTop: (fromIcon ? iconTop : top) + (y - (fromIcon ? iconTop : top)) * Math.min(g, 1)
            readonly property real panelBottom: (fromIcon ? iconBottom : bottom) + (y + height - (fromIcon ? iconBottom : bottom)) * Math.min(g, 1)
            // An end of the card that the panel all but meets, or passes by a little, moves along with it.
            readonly property real drawnTop: joinedTop && (!fromIcon || panelTop < top) ? panelTop : top
            readonly property real drawnBottom: joinedBottom && (!fromIcon || panelBottom > bottom) ? panelBottom : bottom
            function update() {
                if (!bar.menuCard) return;
                const at = bar.menuCard.mapToItem(root, 0, 0);
                top = at.y;
                bottom = at.y + bar.menuCard.height;
                // Kept if the icon goes while its menu is up: closing the last window takes it away.
                if (fromIcon && bar.menuSpot) {
                    iconTop = bar.menuSpot.mapToItem(root, 0, 0).y;
                    iconBottom = iconTop + bar.menuSpot.height;
                }
            }
            function settle() { easing = false; height = Qt.binding(() => wanted); easing = true; }
        }
        FrameAnimation { running: bar.menuCard !== null; onTriggered: geometry.update() }

        Shape {
            visible: bar.menuCard !== null
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: Theme.panel
                strokeColor: Theme.line
                strokeWidth: 1
                PathSvg {
                    path: bar.menuCard ? Outline.path(10, geometry.edge, geometry.edge + geometry.width * geometry.g,
                        geometry.drawnTop, geometry.drawnBottom, geometry.panelTop, geometry.panelBottom, 14, Theme.radius) : ""
                }
            }
        }

        Item {
            x: geometry.edge
            y: geometry.panelTop
            width: geometry.width * geometry.g
            height: geometry.panelBottom - geometry.panelTop
            visible: bar.menuCard !== null
            clip: true
            MouseArea { anchors.fill: parent }
            MenuHost {
                id: menu
                bar: bar
                x: 14
                y: 14 + geometry.y - geometry.panelTop
                width: geometry.width - 28
                height: geometry.height - 28
                opacity: Math.max(0, Math.min((geometry.g - 0.4) * 2, 1))
            }
        }

        // ---- the cards
        Column {
            id: upper
            x: 10; y: 10
            width: bar.side
            spacing: 8
            Clock { bar: bar; visible: !bar.compact }
            Dock { bar: bar }
            Spaces { bar: bar }
            Notify { bar: bar; visible: !bar.compact && root.height >= 760 }
            MediaCard { bar: bar; visible: !bar.compact && media && root.height >= 940 }
        }
        Column {
            id: lower
            x: 10
            y: root.height - 10 - height
            width: bar.side
            spacing: 8
            TrayCard { bar: bar }
            Toggles { bar: bar; visible: root.height >= 700 }
            Plugins { bar: bar }
            Controls { id: controls; bar: bar }
        }
        // The middle: in compact mode the clock, bell and artwork; in full mode weather and load, as room allows.
        Item {
            x: 10
            y: 10 + upper.height
            width: bar.side
            height: Math.max(0, lower.y - y)
            Middle { id: pill; bar: bar; visible: bar.compact; anchors.verticalCenter: parent.verticalCenter }
            Column {
                id: ambient
                visible: !bar.compact
                width: parent.width
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8
                // As much as fits with room to breathe: load first, then the month, weather, and its forecast.
                readonly property int taken: load.needs + (month.visible ? month.needs + spacing : 0)
                MiniCalendar { id: month; bar: bar; visible: ambient.parent.height >= load.needs + needs + 8 }
                Weather { id: weather; bar: bar; visible: shown && ambient.parent.height >= ambient.taken + 80; forecast: ambient.parent.height >= ambient.taken + 150 }
                Load { id: load; bar: bar; visible: ambient.parent.height >= needs }
            }
        }
    }
}
