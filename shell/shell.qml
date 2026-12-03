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
    readonly property var services: [Idle.active, Notices.unread, Sky.now, Store.dnd, Downloads.snap, Permission.flow, Vpn.state, Displays.tinting, Power.automatic, Cover.url, Calendars.revision]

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
            onAsked: bars.instances.find(b => b.screen === modelData)?.openKind("wallpaper")
        }
    }
    LazyLoader { active: Config.standalone; Popups {} }
    LazyLoader { active: Config.standalone; Osd {} }

    // shell/hazel menu launcher
    IpcHandler {
        target: "hazel"
        function menu(kind: string): void { root.focusedBar()?.openKind(kind); }
        function close(): void { bars.instances.forEach(b => b.close()); }
        function dnd(): void { Store.dnd = !Store.dnd; Store.save(); }
        function caffeine(): void { Idle.caffeine = !Idle.caffeine; }
        function night(): void { Displays.toggleNight(); }
    }
}
