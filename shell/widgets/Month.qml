import QtQuick
import Quickshell
import Quickshell.Io
import qs.core

// A month and what is on it: events from iCalendar files, imported or named in the config ("calendars":
// files or folders). The one who holds this draws the heading and moves "shift".
Column {
    id: root

    required property var bar
    property int shift: 0
    property int cellHeight: 34
    property int rows: 0 // most events listed under the grid; 0: all of the day's and five that follow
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
    property bool loaded: false
    readonly property var byDay: {
        const out = {};
        for (const e of events) (out[e.date] || (out[e.date] = [])).push(e);
        return out;
    }
    readonly property var today: byDay[selected] ?? []
    readonly property var shownToday: rows ? today.slice(0, rows) : today
    readonly property var coming: events.filter(e => e.date > selected).slice(0, rows ? Math.max(0, rows - Math.max(1, shownToday.length)) : 5)

    function load() {
        if (reader.running) { again.restart(); return; }
        // Past the grid too, for what comes next.
        reader.exec(["/usr/bin/python3", "-I", helper, "list", key(origin), key(dayFrom(origin, 75))].concat(sources));
        listing.running = true;
    }
    // The file dialog is a window of its own: the menu gets out of its way.
    function bring() {
        Quickshell.execDetached(["/usr/bin/python3", "-I", helper, "import", kept]);
        bar.close();
    }
    function forget(name) { remover.exec(["rm", "-f", "--", kept + "/" + name]); }
    onOriginChanged: load()
    onSourcesChanged: load()
    Component.onCompleted: load()
    Timer { id: again; interval: 150; onTriggered: root.load() }
    Process {
        id: reader
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const found = JSON.parse(text);
                    root.events = found.events;
                    root.files = found.files;
                    root.unread = found.unread;
                    root.loaded = true;
                } catch (e) { console.warn("Calendar:", e); }
            }
        }
    }
    Process {
        id: listing
        command: ["sh", "-c", 'command -v kdialog zenity >/dev/null && echo dialog; ls -1 -- "$1" 2>/dev/null', "sh", root.kept]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").filter(l => l);
                root.dialog = lines[0] === "dialog";
                root.imported = lines.filter(l => /\.ics$/i.test(l));
            }
        }
    }
    Process { id: remover; onExited: root.load() }

    width: parent ? parent.width : 0
    spacing: 6

    Grid {
        columns: 7
        readonly property real cell: root.width / 7
        Repeater {
            model: 7
            Label {
                required property int index
                width: parent.cell; height: 22
                horizontalAlignment: Text.AlignHCenter
                text: Qt.locale().dayName((root.firstDay + index) % 7, Locale.ShortFormat).slice(0, 2)
                font.pixelSize: 11; color: Theme.faded
            }
        }
        Repeater {
            model: 42
            Item {
                id: day
                required property int index
                readonly property date value: root.dayFrom(root.origin, index)
                readonly property string name: root.key(value)
                readonly property bool today: value.toDateString() === now.date.toDateString()
                readonly property bool picked: name === root.selected
                readonly property bool busy: root.byDay[name] !== undefined
                width: parent.cell; height: root.cellHeight
                Rectangle {
                    anchors.centerIn: parent; width: Math.min(32, parent.width - 2); height: Math.min(width, parent.height - 2); radius: 9
                    color: day.today ? Theme.primary : area.containsMouse ? Theme.soft : "transparent"
                    border.width: day.picked && !day.today ? 1 : 0
                    border.color: Theme.primary
                }
                Label {
                    anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: day.busy ? -2 : 0 }
                    text: day.value.getDate()
                    font.pixelSize: 12
                    color: day.today ? Theme.primaryInk : day.value.getMonth() === root.month.getMonth() ? Theme.ink : Theme.alpha(Theme.ink, 0.35)
                }
                Rectangle {
                    visible: day.busy
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 4 }
                    width: 4; height: 4; radius: 2
                    color: day.today ? Theme.primaryInk : Theme.secondary
                }
                MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.chosen = day.name }
            }
        }
    }

    component Event: Entry {
        property var event: ({})
        property bool dated: false
        readonly property string when: (event.start ?? "") === "" ? "All day" : event.start + (event.end ? "–" + event.end : "")
        height: 44
        title: event.title ?? ""
        detail: (dated ? Config.date(new Date(event.date + "T12:00"), "ddd d MMM") + " · " : "") + when + (event.place ? " · " + event.place.replace(/\s+/g, " ") : "")
    }

    Label { topPadding: 2; visible: root.files > 0; text: Config.date(root.selectedDate, "dddd d MMMM"); font.pixelSize: 12 }
    Label { visible: root.files > 0 && root.today.length === 0; text: "Nothing on this day"; font.pixelSize: 11; color: Theme.faded }
    Repeater {
        model: root.shownToday
        Event { required property var modelData; event: modelData; selected: true }
    }
    Label {
        visible: root.today.length > root.shownToday.length
        text: "and " + (root.today.length - root.shownToday.length) + " more on this day"
        font.pixelSize: 11; color: Theme.faded
    }
    Label { topPadding: 2; visible: root.coming.length > 0; text: "Coming up"; font.pixelSize: 11; color: Theme.faded }
    Repeater {
        model: root.coming
        Event { required property var modelData; event: modelData; dated: true; onClicked: root.chosen = modelData.date }
    }

    // Small: importing is done once in a while.
    IconButton {
        visible: root.loaded && root.files === 0 && root.dialog
        code: 0xEC91
        label: "Import .ics"
        outline: true
        height: 24
        onClicked: root.bring()
    }
    Label {
        width: parent.width
        visible: text !== ""
        wrapMode: Text.Wrap; font.pixelSize: 11
        color: root.unread.length ? Theme.error : Theme.faded
        text: root.unread.length ? "Could not read " + root.unread.join(", ")
            : root.loaded && root.files === 0 && !root.dialog ? "To import calendar files here, install kdialog or zenity." : ""
    }
}
