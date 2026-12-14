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
    // "view": "full" or "narrow" keeps one; otherwise it narrows when a window is tiled.
    readonly property bool compact: Config.values.view === "full" ? false : Config.values.view === "narrow" ? true : Compositor.tiled(output)
    readonly property bool right: Config.values.side === "right" // which edge of the screen
    readonly property real k: Config.scale[output] ?? Math.max(0.85, Math.min(screen.height / 1200, 1.35))
    readonly property int targetSide: compact ? 52 : 216
    property real side: targetSide
    Behavior on side { NumberAnimation { duration: 360; easing.type: Easing.OutBack; easing.overshoot: 0.7 } }

    // The open menu: its kind ("" when closed), the card it grows from and the button that opened it.
    property string menuKind: ""
    property Item menuCard: null
    property Item menuSpot: null
    property var menuArg: null
    property string earbuds: "" // the address of the earphones menus/Earbuds.qml was opened for
    property bool byKey: false // opened by a key binding: it gets the keyboard
    property real openness: 0
    property var spots: []

    // Room for the widest menu beside the full bar; only the painted parts take input.
    readonly property int reach: 730
    anchors { top: true; bottom: true; left: !bar.right; right: bar.right }
    // A preview stands clear of the sidebar already there; a first look ("shell/hazel try") has none to clear
    // and closes its menus on a click elsewhere, as the installed one does.
    readonly property bool trying: Quickshell.env("HAZEL_TRY") === "1"
    readonly property int beside: preview && !trying ? 236 : 0
    margins.left: right ? 0 : beside
    margins.right: right ? beside : 0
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
        x: bar.right ? bar.width - width : 0
        width: bar.menuCard ? bar.width : (10 + bar.side) * bar.k
        height: bar.height
    }

    // A click elsewhere closes the menu. The grab waits until the surface has taken its new layer and
    // keyboard mode; asked for any sooner, the compositor drops it at once.
    HyprlandFocusGrab { id: grab; windows: [bar]; onCleared: bar.close() }
    Timer { id: grabbing; interval: 120; onTriggered: grab.active = bar.menuKind !== "" && (!bar.preview || bar.trying) }

    function cardOf(item) {
        while (item && item.hosted === undefined) item = item.parent;
        return item;
    }
    function register(kind, item) { spots.push({ kind: kind, item: item }); }
    // Opened by key or command: grow from the button for that menu if it is on screen, else from the controls.
    // A password request and the control center grow from the middle of the bar, wherever that is in this view.
    function middle() { return compact ? (pill.visible ? pill : controls) : weather.visible ? weather : load.visible ? load : controls; }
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
        // A grab held from the menu before is dropped by the compositor when this one changes the keyboard mode (the
        // download prompt takes it whole), and that would close the new menu: let go, and take it again.
        grab.active = false;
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
    property int configuring: 0 // settings pages open: the view and the cards are changed from there
    // The card an open menu grows from may have just changed or gone.
    function anchor() {
        if (!menuCard || (menuKind !== "auth" && menuKind !== "control" && menuKind !== "settings")) return;
        menuSpot = null;
        menuCard = menuKind === "settings" ? controls : middle();
        geometry.update();
    }
    onCompactChanged: {
        if (menuKind === "auth" || configuring > 0) Qt.callLater(anchor);
        else close();
    }
    Connections { target: Arrangement; function onKeyChanged() { Qt.callLater(bar.anchor); } }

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
        anchor.rect.x: bar.right ? bar.width - (10 + bar.side + 8) * bar.k - implicitWidth : (10 + bar.side + 8) * bar.k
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
            radius: Theme.round(12)
            color: Theme.phantom ? "transparent" : Theme.veil(0.27)
            border.color: Theme.phantom ? "transparent" : Theme.line
            NierPaper { rules: false }
            Slab { lean: 3; drop: 4; dots: false; fill: Theme.veil(0.27) }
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

        // Phantom's menus throw a hard red shadow.
        Shape {
            visible: bar.menuCard !== null && Theme.phantom
            anchors.fill: parent
            transform: [Scale { origin.x: root.width / 2; xScale: bar.right ? -1 : 1 }, Translate { x: 6; y: 7 }]
            ShapePath {
                fillColor: Theme.primary
                strokeColor: "transparent"
                PathSvg { path: outline.path }
            }
        }
        Shape {
            visible: bar.menuCard !== null
            anchors.fill: parent
            transform: Scale { origin.x: root.width / 2; xScale: bar.right ? -1 : 1 } // drawn for the left edge
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillColor: Theme.panel
                strokeColor: Theme.phantom ? Theme.ink : Theme.line
                strokeWidth: Theme.phantom ? 2 : 1
                PathSvg {
                    id: outline
                    path: bar.menuCard ? Outline.path(10, geometry.edge, geometry.edge + geometry.width * geometry.g,
                        geometry.drawnTop, geometry.drawnBottom, geometry.panelTop, geometry.panelBottom, Theme.round(14), Theme.radius) : ""
                }
            }
        }

        Item {
            x: bar.right ? root.width - geometry.edge - width : geometry.edge
            y: geometry.panelTop
            width: geometry.width * geometry.g
            height: geometry.panelBottom - geometry.panelTop
            visible: bar.menuCard !== null
            clip: true
            MouseArea { anchors.fill: parent }
            NierPaper {}
            Halftone {}
            MenuHost {
                id: menu
                bar: bar
                x: bar.right ? 14 + parent.width - geometry.width : 14
                y: 14 + geometry.y - geometry.panelTop
                width: geometry.width - 28
                height: geometry.height - 28
                opacity: Math.max(0, Math.min((geometry.g - 0.4) * 2, 1))
            }
        }

        // ---- the cards: each stays where it is made and is given its place from the arrangement. (Moving them
        // between layout columns can leave a card undrawn.)
        QtObject {
            id: stacks
            readonly property int gap: 8
            readonly property real left: upper.x
            readonly property real width: bar.side
            function start(group) { return group === "top" ? upper.y : group === "bottom" ? lower.y : between.y + (between.height - height("middle")) / 2; }
            function shows(group) { return group !== "middle" || !bar.compact; }
            readonly property var slots: ({
                clock: clockAt, dock: dockAt, spaces: spacesAt, notify: notifyAt, media: mediaAt, tray: trayAt, toggles: togglesAt,
                plugins: pluginsAt, controls: controlsAt, calendar: calendarAt, weather: weatherAt, load: loadAt
            })
            function groupOf(name) { return ["top", "middle", "bottom"].find(g => Arrangement.now[g].includes(name)) ?? "top"; }
            // The height of a group's cards before the one named, or of all of them.
            function above(group, name) {
                let sum = 0;
                for (const other of Arrangement.now[group]) {
                    if (other === name) break;
                    const takes = slots[other].takes;
                    if (takes > 0) sum += takes + gap;
                }
                return sum;
            }
            function height(group) { return Math.max(0, above(group, "") - gap); }
            // The height of all the cards above and below the middle but one, with a gap for each. That one is
            // not looked at: its own height is being worked out from this.
            function besides(name) {
                let sum = 0;
                for (const other of Arrangement.now.top.concat(Arrangement.now.bottom)) {
                    if (other === name) continue;
                    const takes = slots[other].takes;
                    if (takes > 0) sum += takes + gap;
                }
                return sum;
            }
            // What the dock may take of the narrow bar and still leave "middle" for the card there.
            function dockRoom(middle) { return root.height - 28 - besides("dock") - middle; }
        }
        // Where the cards at the top and at the bottom are, and the room between them.
        Item { id: upper; x: bar.right ? root.width - 10 - width : 10; y: 10; width: bar.side; height: stacks.height("top") }
        Item { id: lower; x: upper.x; y: root.height - 10 - height; width: bar.side; height: stacks.height("bottom") }
        Item {
            id: between
            x: upper.x
            y: 10 + upper.height
            width: bar.side
            height: Math.max(0, lower.y - y)
            Middle { id: pill; bar: bar; room: between.height - 16; visible: bar.compact && room >= least; anchors.verticalCenter: parent.verticalCenter }
        }
        // In the middle, as much as fits with room to breathe: load first, then the month, weather and its
        // forecast.
        // Which cards go slim. Every card says how tall it is full and slim. When all the cards wanted here do not fit
        // the height, the ones the user did not give priority go slim first, in the order of Arrangement.slimOrder,
        // then the others; the ones the user forced are slim anyway. (Reads only what does not depend on slimming.)
        QtObject {
            id: fit
            readonly property real available: root.height - 20
            readonly property var cards: stacks.slots
            function card(name) { return cards[name].children[0]; }
            function wants(name) {
                if (bar.compact || Arrangement.hidden(name)) return false;
                if (name === "calendar" || name === "load") return true;
                if (name === "weather") return weather.shown;
                return card(name).visible;
            }
            readonly property var slimmed: {
                const out = {}, all = Arrangement.slimOrder.filter(n => wants(n));
                for (const name of all) if (Arrangement.forcedSlim(name)) out[name] = true;
                const total = () => all.reduce((sum, n) => sum + (out[n] ? card(n).slimNeeds : card(n).fullNeeds) + stacks.gap, 0);
                let sum = total();
                if (Config.values.autoSlim !== false && sum > available) {
                    for (const first of [false, true])
                        for (const name of all) {
                            if (sum <= available) break;
                            if (out[name] || Arrangement.priority(name) !== first) continue;
                            out[name] = true;
                            sum -= card(name).fullNeeds - card(name).slimNeeds;
                        }
                }
                return out;
            }
            function slim(name) { return slimmed[name] === true; }
        }
        QtObject {
            id: ambient
            readonly property real room: between.height
            readonly property bool loadFits: !Arrangement.hidden("load") && room >= load.needs
            readonly property bool monthFits: !Arrangement.hidden("calendar") && room >= (loadFits ? load.needs + stacks.gap : 0) + month.needs
            readonly property real taken: (loadFits ? load.needs : 0) + (monthFits ? month.needs + stacks.gap : 0)
        }

        Placed { id: clockAt; stacks: stacks; name: "clock"; Clock { bar: bar; visible: !bar.compact; slim: fit.slim("clock") } }
        Placed { id: dockAt; stacks: stacks; name: "dock"; Dock { bar: bar; most: stacks.dockRoom(pill.full); slim: fit.slim("dock") } }
        Placed { id: spacesAt; stacks: stacks; name: "spaces"; Spaces { bar: bar; slim: fit.slim("spaces") } }
        Placed { id: notifyAt; stacks: stacks; name: "notify"; Notify { bar: bar; visible: !bar.compact && root.height >= 760; slim: fit.slim("notify") } }
        Placed { id: mediaAt; stacks: stacks; name: "media"; MediaCard { bar: bar; visible: !bar.compact && media && root.height >= 940; slim: fit.slim("media") } }
        Placed { id: trayAt; stacks: stacks; name: "tray"; TrayCard { bar: bar; slim: fit.slim("tray") } }
        Placed { id: togglesAt; stacks: stacks; name: "toggles"; Toggles { bar: bar; visible: root.height >= 700; slim: fit.slim("toggles") } }
        Placed { id: pluginsAt; stacks: stacks; name: "plugins"; Plugins { bar: bar; slim: fit.slim("plugins") } }
        Placed { id: controlsAt; stacks: stacks; name: "controls"; Controls { id: controls; bar: bar; slim: fit.slim("controls") } }
        Placed { id: calendarAt; stacks: stacks; name: "calendar"; MiniCalendar { id: month; bar: bar; visible: ambient.monthFits; slim: fit.slim("calendar") } }
        Placed {
            id: weatherAt; stacks: stacks; name: "weather"
            Weather { id: weather; bar: bar; visible: shown && ambient.room >= ambient.taken + slimNeeds; slim: fit.slim("weather") }
        }
        Placed { id: loadAt; stacks: stacks; name: "load"; Load { id: load; bar: bar; visible: ambient.loadFits; slim: fit.slim("load") } }
    }
}
