import QtQuick
import qs.core
import qs.widgets

Menu {
    id: menu
    title: "Displays"
    titleCode: 0xEA89
    menuWidth: 380
    Screens { bar: menu.bar }
    Rectangle { width: parent.width; height: 1; color: Theme.line }
    IdleTimes { width: parent.width }
}
