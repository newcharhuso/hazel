import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.widgets

// The month, and what is on it: events from iCalendar files, imported here or named in the config
// ("calendars": files or folders).
Menu {
    id: menu
    menuWidth: 360
    property int shift: 0
    SystemClock { id: now; precision: SystemClock.Minutes }
    readonly property date month: new Date(now.date.getFullYear(), now.date.getMonth() + shift, 1)
    readonly property int firstDay: Qt.locale().firstDayOfWeek % 7
    readonly property date origin: new Date(month.getFullYear(), month.getMonth(), 1 - (month.getDay() - firstDay + 7) % 7)
    function key(d) { return Qt.formatDate(d, "yyyy-MM-dd"); }
    function dayFrom(d, days) { return new Date(d.getFullYear(), d.getMonth(), d.getDate() + days); }
    property string chosen: "" // the day clicked; none: today, or the first of another month
    readonly property string selected: chosen || key(shift === 0 ? now.date : month)
    readonly property date selectedDate: new Date(Number(selected.slice(0, 4)), Number(selected.slice(5, 7)) - 1, Number(selected.slice(8, 10)))
    onShiftChanged: chosen = ""

    readonly property string helper: Quickshell.shellDir + "/agenda.py"
    readonly property string kept: (Quickshell.env("XDG_DATA_HOME") || Config.home + "/.local/share") + "/hazel-calendars"
    readonly property var sources: [kept].concat((Config.values.calendars ?? []).map(p => Config.path(p)))
    property var events: []
    property var imported: []
    property var unread: []
    property int files: 0
    property bool dialog: false
    property string armed: "" // the imported file about to be removed
    readonly property var byDay: {
        const out = {};
        for (const e of events) (out[e.date] || (out[e.date] = [])).push(e);
        return out;
    }
    readonly property var today: byDay[selected] ?? []
    readonly property var coming: events.filter(e => e.date > selected).slice(0, 5)

    function load() {
        if (reader.running) { again.restart(); return; }
        // Past the grid too, for what comes next.
        reader.exec(["/usr/bin/python3", "-I", helper, "list", key(origin), key(dayFrom(origin, 75))].concat(sources));
        listing.running = true;
    }
    onOriginChanged: load()
    onSourcesChanged: load()
    Component.onCompleted: load()
    Timer { id: again; interval: 150; onTriggered: menu.load() }
    Process {
        id: reader
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const found = JSON.parse(text);
                    menu.events = found.events;
                    menu.files = found.files;
                    menu.unread = found.unread;
                } catch (e) { console.warn("Calendar:", e); }
            }
        }
    }
    Process {
        id: listing
        command: ["sh", "-c", 'command -v kdialog zenity >/dev/null && echo dialog; ls -1 -- "$1" 2>/dev/null', "sh", menu.kept]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").filter(l => l);
                menu.dialog = lines[0] === "dialog";
                menu.imported = lines.filter(l => /\.ics$/i.test(l));
            }
        }
    }
    Process { id: remover; onExited: menu.load() }
    // The file dialog is a window of its own: the menu gets out of its way.
    function bring() {
        Quickshell.execDetached(["/usr/bin/python3", "-I", helper, "import", kept]);
        bar.close();
    }

    title: Config.date(month, "MMMM yyyy")
    tools: [
        IconButton { code: 0xEC91; visible: menu.dialog; onClicked: menu.bring() },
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
                readonly property date value: menu.dayFrom(menu.origin, index)
                readonly property string name: menu.key(value)
                readonly property bool today: value.toDateString() === now.date.toDateString()
                readonly property bool picked: name === menu.selected
                readonly property bool busy: menu.byDay[name] !== undefined
                width: parent.cell; height: 34
                Rectangle {
                    anchors.centerIn: parent; width: 32; height: 30; radius: 9
                    color: day.today ? Theme.primary : area.containsMouse ? Theme.soft : "transparent"
                    border.width: day.picked && !day.today ? 1 : 0
                    border.color: Theme.primary
                }
                Label {
                    anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: day.busy ? -2 : 0 }
                    text: day.value.getDate()
                    font.pixelSize: 12
                    color: day.today ? Theme.primaryInk : day.value.getMonth() === menu.month.getMonth() ? Theme.ink : Theme.alpha(Theme.ink, 0.35)
                }
                Rectangle {
                    visible: day.busy
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 5 }
                    width: 4; height: 4; radius: 2
                    color: day.today ? Theme.primaryInk : Theme.secondary
                }
                MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: menu.chosen = day.name }
            }
        }
    }

    component Event: Entry {
        property var event: ({})
        property bool dated: false
        readonly property string when: (event.start ?? "") === "" ? "All day" : event.start + (event.end ? "–" + event.end : "")
        height: 48
        title: event.title ?? ""
        detail: (dated ? Config.date(new Date(event.date + "T12:00"), "ddd d MMM") + " · " : "") + when + (event.place ? " · " + event.place.replace(/\s+/g, " ") : "")
    }

    Label { topPadding: 4; visible: menu.files > 0; text: Config.date(menu.selectedDate, "dddd d MMMM"); font.pixelSize: 12 }
    Label { visible: menu.files > 0 && menu.today.length === 0; text: "Nothing on this day"; font.pixelSize: 11; color: Theme.faded }
    Repeater {
        model: menu.today
        Event { required property var modelData; event: modelData; selected: true }
    }
    Label { topPadding: 4; visible: menu.coming.length > 0; text: "Coming up"; font.pixelSize: 11; color: Theme.faded }
    Repeater {
        model: menu.coming
        Event { required property var modelData; event: modelData; dated: true; onClicked: menu.chosen = modelData.date }
    }

    Entry {
        visible: menu.files === 0 && menu.dialog
        code: 0xEC91
        title: "Import a calendar file"
        detail: "An .ics export from any calendar"
        onClicked: menu.bring()
    }
    Label {
        width: parent.width
        visible: text !== ""
        wrapMode: Text.Wrap; font.pixelSize: 11
        color: menu.unread.length ? Theme.error : Theme.faded
        text: menu.unread.length ? "Could not read " + menu.unread.join(", ")
            : menu.files === 0 && !menu.dialog ? "To import calendar files here, install kdialog or zenity." : ""
    }
    Label { topPadding: 4; visible: menu.imported.length > 0; text: "Imported files"; font.pixelSize: 11; color: Theme.faded }
    Repeater {
        model: menu.imported
        Entry {
            id: file
            required property string modelData
            readonly property bool waiting: menu.armed === modelData
            height: 32
            title: waiting ? "Again to remove " + modelData : modelData
            selected: waiting
            IconButton {
                code: 0xEB41
                onClicked: {
                    if (!file.waiting) { menu.armed = file.modelData; return; }
                    menu.armed = "";
                    remover.exec(["rm", "-f", "--", menu.kept + "/" + file.modelData]);
                }
            }
        }
    }
}
