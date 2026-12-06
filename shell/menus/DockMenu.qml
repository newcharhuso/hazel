import QtQuick
import Quickshell
import qs.core
import qs.widgets

// What can be done with a program in the dock: its windows, starting it, pinning it, and its tray menu.
Menu {
    id: menu
    readonly property string cls: bar.menuArg ?? ""
    // Looked up as the dock changes: windows open and close while this is up.
    readonly property var app: Apps.model.apps.find(a => a.cls.toLowerCase() === cls.toLowerCase()) ?? null
    readonly property var entry: DesktopEntries.heuristicLookup(app?.id ?? cls)
    readonly property var windows: (app?.windows ?? []).map(address => Compositor.clients.find(c => c.address === address)).filter(c => c)
    readonly property bool pinned: Apps.pinned(cls)
    title: rows.trail.length ? rows.trail[rows.trail.length - 1].text : entry?.name || app?.tray?.title || cls
    menuWidth: 320
    tools: [ IconButton { code: 0xEA60; visible: rows.trail.length > 0; onClicked: rows.trail = rows.trail.slice(0, -1) } ]
    Component.onCompleted: Compositor.refresh() // window titles change without telling

    component Heading: Label { topPadding: 4; font.pixelSize: 11; color: Theme.faded }
    component Act: Entry { height: 32 }

    Column {
        width: parent.width
        spacing: 6
        visible: rows.trail.length === 0

        Item {
            visible: menu.windows.length > 0
            width: parent.width
            height: heading.implicitHeight
            Heading { id: heading; text: menu.windows.length === 1 ? "Window" : "Windows" }
            Heading { anchors.right: parent.right; text: "bring here · float · close" }
        }
        Repeater {
            model: menu.windows
            Entry {
                id: win
                required property var modelData
                title: modelData.title || menu.cls
                detail: "Workspace " + modelData.workspace.name.replace("special:", "") + (modelData.floating ? " · floating" : "")
                selected: modelData.address === Compositor.active
                onClicked: { Compositor.focusWindow(modelData.address); menu.bar.close(); }
                IconButton { code: 0xFD87; onClicked: { Compositor.bringWindow(win.modelData.address, menu.bar.output); menu.bar.close(); } }
                IconButton { code: 0xED35; onClicked: Compositor.toggleFloating(win.modelData.address) }
                IconButton { code: 0xEB55; onClicked: Compositor.closeWindow(win.modelData.address) }
            }
        }

        Act {
            visible: menu.entry !== null
            code: 0xEB0B
            title: menu.windows.length ? "New window" : "Open"
            onClicked: { Apps.start(menu.entry); menu.bar.close(); }
        }
        Repeater {
            model: menu.entry?.actions ?? []
            Act {
                required property var modelData
                code: 0xEA99
                title: modelData.name
                onClicked: { Apps.count(menu.entry); modelData.execute(); menu.bar.close(); }
            }
        }
        Act {
            code: menu.pinned ? 0xF68D : 0xEC9C
            title: menu.pinned ? "Unpin from the dock" : "Pin to the dock"
            // Unpinning a program with nothing open takes its cell away, and this menu with it.
            onClicked: {
                const gone = menu.pinned && menu.windows.length === 0 && !menu.app?.tray;
                Apps.pin(menu.cls, menu.entry?.id ?? menu.cls, !menu.pinned);
                if (gone) menu.bar.close();
            }
        }
        Act {
            visible: menu.windows.length > 1
            code: 0xEB55
            title: "Close all windows"
            onClicked: { menu.windows.forEach(w => Compositor.closeWindow(w.address)); menu.bar.close(); }
        }
        Heading { visible: (menu.app?.tray?.hasMenu ?? false); text: "From the program" }
    }
    TrayItems { id: rows; bar: menu.bar; item: menu.app?.tray?.hasMenu ? menu.app.tray : null; visible: item !== null }
}
