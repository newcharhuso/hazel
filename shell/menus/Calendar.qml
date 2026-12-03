import QtQuick
import Quickshell
import qs.core
import qs.widgets

Menu {
    id: menu
    menuWidth: 320
    property int shift: 0
    SystemClock { id: now; precision: SystemClock.Minutes }
    readonly property date month: new Date(now.date.getFullYear(), now.date.getMonth() + shift, 1)
    readonly property int firstDay: Qt.locale().firstDayOfWeek % 7
    title: Config.date(month, "MMMM yyyy")
    tools: [
        IconButton { code: 0xEA60; onClicked: menu.shift-- },
        IconButton { code: 0xEA61; onClicked: menu.shift++ }
    ]
    Grid {
        columns: 7
        readonly property real cell: menu.view.width / 7
        Repeater {
            model: 7
            Label {
                required property int index
                width: parent.cell; height: 24
                horizontalAlignment: Text.AlignHCenter
                text: Qt.locale().dayName((menu.firstDay + index) % 7, Locale.ShortFormat).slice(0, 2)
                font.pixelSize: 11; color: Theme.faded
            }
        }
        Repeater {
            model: 42
            Item {
                id: day
                required property int index
                readonly property int lead: (menu.month.getDay() - menu.firstDay + 7) % 7
                readonly property date value: new Date(menu.month.getFullYear(), menu.month.getMonth(), 1 - lead + index)
                readonly property bool today: value.toDateString() === now.date.toDateString()
                width: parent.cell; height: 32
                Rectangle { anchors.centerIn: parent; width: 30; height: 28; radius: 9; color: Theme.primary; visible: day.today }
                Label {
                    anchors.centerIn: parent
                    text: day.value.getDate()
                    font.pixelSize: 12
                    color: day.today ? Theme.primaryInk : (day.value.getMonth() === menu.month.getMonth() ? Theme.ink : Theme.alpha(Theme.ink, 0.35))
                }
            }
        }
    }
}
