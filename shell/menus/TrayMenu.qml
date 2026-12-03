import QtQuick
import qs.core
import qs.widgets

// A tray item's own menu; submenus open in place.
Menu {
    id: menu
    readonly property var item: bar.menuArg
    title: rows.trail.length ? rows.trail[rows.trail.length - 1].text : (item?.tooltipTitle || item?.title || item?.id || "Tray")
    menuWidth: 300
    tools: [ IconButton { code: 0xEA60; visible: rows.trail.length > 0; onClicked: rows.trail = rows.trail.slice(0, -1) } ]
    TrayItems { id: rows; bar: menu.bar; item: menu.item }
}
