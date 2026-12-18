//@ pragma UseQApplication
//@ pragma Env QT_IMAGEIO_MAXALLOC=1024
// Hazel: a desktop shell for Hyprland on Quickshell: wallpaper, sidebar and menus, notifications,
// idle handling and volume popups. Start it with shell/hazel (see there).
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.core

ShellRoot {
    id: root

    // One monitor only: for a preview beside another shell, or for trying things out.
    readonly property string only: Quickshell.env("HAZEL_PREVIEW") || Quickshell.env("HAZEL_MONITOR") || ""
    readonly property var screens: Quickshell.screens.filter(s => only === "" || s.name === only)
    // Singletons wake when first used; these have work to do from the start.
    readonly property var services: [Idle.active, Notices.unread, Sky.now, Store.dnd, Downloads.snap, Permission.flow, Vpn.state, Tunnels.installed, Displays.tinting, Power.automatic, Cover.url, Calendars.revision, Thumbs.files, PhoneReport.enabled, Edgepad.enabled]

    function focusedBar() {
        const focused = Hyprland.focusedMonitor?.name;
        return bars.instances.find(b => b.screen.name === focused) ?? bars.instances[0];
    }

    // The engine asks for approval: open the prompt where the user is, with its chime.
    Connections {
        target: Downloads
        function onPromptWanted() {
            if (!Config.standalone) return;
            root.focusedBar()?.show("approve");
            Downloads.chime();
        }
    }

    // A program wants permission: the password question opens on the sidebar in use.
    Connections {
        target: Permission
        function onFlowChanged() {
            const holder = bars.instances.find(b => b.menuKind === "auth");
            if (!Permission.flow) holder?.close();
            else if (!holder) root.focusedBar()?.openKind("auth");
        }
    }

    Variants {
        id: bars
        model: root.screens
        delegate: Bar {
            required property var modelData
            screen: modelData
            preview: !Config.standalone
        }
    }
    Variants {
        model: Config.standalone ? root.screens : []
        delegate: Wallpaper {
            required property var modelData
            screen: modelData
            output: modelData.name
            onAsked: (x, y) => { desktop.screen = modelData; desktop.at = Qt.point(x, y); desktop.active = true; }
        }
    }
    // The desktop's right-click menu, and the widgets added from it (see core/Desk).
    LazyLoader {
        id: desktop
        property var screen: null
        property point at
        DeskMenu {
            screen: desktop.screen
            at: desktop.at
            onWallpaper: bars.instances.find(b => b.screen === desktop.screen)?.openKind("wallpaper")
            onDone: desktop.active = false
        }
    }
    Variants {
        model: Config.standalone ? Desk.ids : []
        delegate: DeskWindow {
            required property string modelData
            uid: modelData
        }
    }
    LazyLoader { active: Config.standalone; Popups {} }
    LazyLoader { active: Config.standalone; Osd {} }
    Switcher { id: windowSwitch }
    // A finger on the touchpad's bottom edge works the switcher: sliding picks, lifting switches.
    Connections {
        target: Edgepad
        function onSwitchStarted() { if (Config.values.switcher !== false) windowSwitch.step(1); }
        function onSwitchMoved(steps) { for (let i = 0; i < Math.abs(steps) && windowSwitch.open; i++) windowSwitch.step(steps > 0 ? 1 : -1); }
        function onSwitchEnded() { windowSwitch.commit(); }
    }
    // the "Activate Linux" watermark, on every screen's desktop
    Variants {
        model: Config.standalone && Config.values.activateLinux === true ? root.screens : []
        delegate: Watermark {
            required property var modelData
            screen: modelData
        }
    }

    // shell/hazel menu launcher
    IpcHandler {
        target: "hazel"
        function menu(kind: string): void { root.focusedBar()?.openKind(kind); }
        function close(): void { bars.instances.forEach(b => b.close()); }
        function dnd(): void { Store.dnd = !Store.dnd; Store.save(); }
        function caffeine(): void { Idle.caffeine = !Idle.caffeine; }
        function night(): void { Displays.toggleNight(); }
        // The Super+Tab switcher: next, prev, commit or cancel; "release" is Super let go, which opens the launcher if nothing was being switched.
        function switcher(op: string): void {
            if (op === "release" && !windowSwitch.open) { if (Date.now() - windowSwitch.closedAt > 500) root.focusedBar()?.openKind("launcher"); return; } // a tap of Super
            if (!Config.standalone || Config.values.switcher === false) return;
            if (op === "next") windowSwitch.step(1); else if (op === "prev") windowSwitch.step(-1); else if (op === "release" || op === "commit") windowSwitch.release(); else if (op === "cancel") windowSwitch.cancel();
        }
    }
}
