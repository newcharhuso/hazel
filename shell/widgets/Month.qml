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
    property int rows: 0 // most events listed under the grid; 0: all of the day's and those that follow
    property int listHeight: 0 // set: what is under the grid keeps this height and scrolls
    property bool checking: false // show repeated entries instead of the day
    property bool mini: false     // the grid alone, small; a click on a day is handed on
    signal opened(string day)
    SystemClock { id: now; precision: SystemClock.Minutes }
    readonly property date month: new Date(now.date.getFullYear(), now.date.getMonth() + shift, 1)
    // 0 is Sunday. The day picked in the calendar menu, else "weekStart" from the config, else the date locale.
    readonly property int firstDay: {
        const named = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"].indexOf(String(Store.calendarWeekStart || (Config.values.weekStart ?? "")).toLowerCase());
        return named >= 0 ? named : Qt.locale().firstDayOfWeek % 7;
    }
    readonly property date origin: new Date(month.getFullYear(), month.getMonth(), 1 - (month.getDay() - firstDay + 7) % 7)
    function key(d) { return Qt.formatDate(d, "yyyy-MM-dd"); }
    function dayFrom(d, days) { return new Date(d.getFullYear(), d.getMonth(), d.getDate() + days); }
    property string chosen: "" // the day clicked; none: today, or the first of another month
    readonly property string selected: chosen || key(shift === 0 ? now.date : month)
    readonly property date selectedDate: new Date(Number(selected.slice(0, 4)), Number(selected.slice(5, 7)) - 1, Number(selected.slice(8, 10)))
    onShiftChanged: chosen = ""

    readonly property string helper: Calendars.helper
    readonly property string kept: Calendars.kept
    readonly property int revision: Calendars.revision
    onRevisionChanged: load()
    readonly property string listed: JSON.stringify(Config.values.calendars ?? [])
    readonly property var sources: [kept].concat(JSON.parse(listed).map(p => Config.path(p)))
    property var found: []   // as read
    property int copies: 0   // identical entries from several calendars, already shown once
    // Entries that differ in their room only: same day, times and title.
    readonly property var repeats: {
        const groups = {};
        for (const e of found) {
            const key = [e.date, e.start, e.end, e.title.trim()].join("\n");
            (groups[key] || (groups[key] = [])).push(e);
        }
        return Object.values(groups).filter(g => g.length > 1);
    }
    readonly property int extra: repeats.reduce((sum, g) => sum + g.length - 1, 0)
    // Combining changes only what is shown; no calendar file is touched.
    readonly property var events: {
        if (!Store.calendarCombine) return found;
        const known = {};
        const out = [];
        for (const e of found) {
            const key = [e.date, e.start, e.end, e.title.trim()].join("\n");
            const first = known[key];
            if (first === undefined) { out.push(known[key] = Object.assign({}, e)); continue; }
            const join = (a, b) => [...new Set([a, b].filter(x => x).join(" / ").split(" / "))].join(" / ");
            first.place = join(first.place, e.place);
            first.tags = [...new Set([first.tags, e.tags].filter(x => x).join(", ").split(", "))].join(", ");
            first.files = [...new Set((first.files ?? []).concat(e.files ?? []))];
        }
        return out;
    }
    property var imported: []
    property var unread: []
    property var linked: []  // files read where they are, from the config's "calendars"
    property var missing: [] // places named there that do not exist
    property int files: 0
    property bool dialog: false
    property bool loaded: false
    // Days with something special get a colour. An event is of the first kind whose pattern is found in its
    // categories or title; kinds in the config ("calendarKinds") come before the built-in ones.
    readonly property var kinds: {
        const out = [];
        for (const k of (Config.values.calendarKinds ?? []).concat([
            { match: "holiday|feiertag|ferien|tatil|bayram", color: String(Theme.error) },
            { match: "birthday|bday|geburtstag|do\u011fum ?g\u00fcn\u00fc", color: String(Theme.tertiary) }
        ])) {
            try { if (k.match && k.color) out.push({ pattern: new RegExp(k.match, "i"), color: k.color }); }
            catch (e) { console.warn("Calendar kind:", e); }
        }
        return out;
    }
    // A calendar can be set to fill its days; that goes before what its events are called.
    function filled(file) { return (Store.calendarFilled ?? []).includes(file); }
    function fill(file) {
        Store.calendarFilled = filled(file) ? Store.calendarFilled.filter(f => f !== file) : (Store.calendarFilled ?? []).concat([file]);
        Store.save();
    }
    // -2: from a filled calendar; -1: nothing special; else an index into kinds
    function kindOf(e) { return (e.files ?? []).some(f => filled(f)) ? -2 : kinds.findIndex(k => k.pattern.test((e.tags ?? "") + " " + (e.title ?? ""))); }
    function colorOf(kind) { return kind === -2 ? Theme.blue : kind < 0 ? Theme.secondary : Qt.color(kinds[kind].color); }
    readonly property var byDay: {
        const out = {};
        for (const e of events) (out[e.date] || (out[e.date] = [])).push(e);
        return out;
    }
    // For each day with events: its kinds, filled calendars and then special ones first, -1 standing for all others.
    readonly property var marks: {
        const out = {};
        for (const day in byDay)
            out[day] = [...new Set(byDay[day].map(e => kindOf(e)))].sort((a, b) => (a === -1 ? 999 : a) - (b === -1 ? 999 : b));
        return out;
    }
    readonly property var today: byDay[selected] ?? []
    readonly property var shownToday: rows ? today.slice(0, rows) : today
    readonly property var coming: events.filter(e => e.date > selected).slice(0, rows ? Math.max(0, rows - Math.max(1, shownToday.length)) : listHeight ? 40 : 5)
    onSelectedChanged: under.contentY = 0
    onCheckingChanged: under.contentY = 0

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
                    root.found = found.events;
                    root.copies = found.copies;
                    root.files = found.files;
                    root.unread = found.unread;
                    root.linked = found.paths.filter(p => !p.startsWith(root.kept + "/"));
                    root.missing = found.missing.filter(p => p !== root.kept);
                    root.loaded = true;
                } catch (e) { console.warn("Calendar:", e); }
            }
        }
    }
    Process {
        id: listing
        command: ["sh", "-c", 'python3 "$2" && echo dialog; ls -1 -- "$1" 2>/dev/null', "sh", root.kept, Quickshell.shellDir + "/choose.py"]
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
                width: parent.cell; height: root.mini ? 18 : 22
                horizontalAlignment: Text.AlignHCenter
                text: Qt.locale().dayName((root.firstDay + index) % 7, Locale.ShortFormat).slice(0, 2)
                font.pixelSize: root.mini ? 10 : 11; color: Theme.faded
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
                readonly property bool picked: !root.mini && name === root.selected
                readonly property var found: root.marks[name] ?? []
                readonly property bool busy: found.length > 0
                readonly property bool special: busy && found[0] !== -1
                readonly property color tint: special ? root.colorOf(found[0]) : "transparent"
                width: parent.cell; height: root.cellHeight
                Star { visible: Theme.phantom && day.today; anchors.centerIn: parent; width: Math.min(40, parent.width + 6); height: width; rotation: -8; color: Theme.primary }
                Rectangle {
                    visible: !(Theme.phantom && day.today)
                    anchors.centerIn: parent; width: Math.min(32, parent.width - 2); height: Math.min(width, parent.height - 2); radius: Theme.round(9)
                    color: day.today ? Theme.primary : day.special ? (Theme.dotted ? (area.containsMouse ? Theme.glassMore : Theme.glass) : Theme.alpha(day.tint, area.containsMouse ? 0.45 : 0.3))
                        : area.containsMouse ? Theme.soft : "transparent"
                    opacity: day.value.getMonth() === root.month.getMonth() || day.today ? 1 : 0.5
                    border.width: day.today ? (day.special ? 2 : 0) : day.picked ? 1 : 0
                    border.color: day.today ? day.tint : Theme.primary
                }
                Label {
                    anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: !day.busy ? 0 : root.mini ? -1.5 : -2 }
                    text: day.value.getDate()
                    rotation: Theme.phantom && day.today ? -8 : 0
                    font.family: Theme.phantom && day.today ? Theme.display : Theme.font
                    font.pixelSize: root.mini ? 11 : 12
                    color: day.today ? Theme.primaryInk : day.value.getMonth() === root.month.getMonth() ? Theme.ink : Theme.alpha(Theme.ink, 0.35)
                }
                // one dot for each kind of thing on the day
                Row {
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: root.mini ? 2 : 4 }
                    spacing: 2
                    Repeater {
                        model: day.found.slice(0, 3)
                        Rectangle {
                            required property int modelData
                            width: root.mini ? 3 : 4; height: width; radius: Theme.round(width / 2)
                            color: day.today ? Theme.primaryInk : root.colorOf(modelData)
                        }
                    }
                }
                MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.mini ? root.opened(day.name) : root.chosen = day.name }
            }
        }
    }

    component Event: Entry {
        property var event: ({})
        property bool dated: false
        readonly property string when: (event.start ?? "") === "" ? "All day" : event.start + (event.end ? "–" + event.end : "")
        readonly property int kind: root.kindOf(event)
        height: 44
        mark: kind === -1 ? "transparent" : root.colorOf(kind)
        title: event.title ?? ""
        detail: (dated ? Config.date(new Date(event.date + "T12:00"), "ddd d MMM") + " · " : "") + when + (event.place ? " · " + event.place.replace(/\s+/g, " ") : "")
    }

    Item {
        visible: !root.mini
        width: parent.width
        height: root.listHeight || list.implicitHeight
        Flickable {
            id: under
            anchors.fill: parent
            contentHeight: list.implicitHeight
            clip: true
            interactive: contentHeight > height
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: list
                width: parent.width
                spacing: 6

                Column {
                    width: parent.width
                    spacing: 6
                    visible: !root.checking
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

                        Label {
                            width: parent.width
                            visible: text !== ""
                            wrapMode: Text.Wrap; font.pixelSize: 11
                            color: root.unread.length ? Theme.error : Theme.faded
                            text: root.unread.length ? "Could not read " + root.unread.join(", ")
                                : root.loaded && root.files === 0 && !root.dialog ? "To import calendar files here, set up a desktop portal or install zenity or kdialog." : ""
                        }
                }

                Column {
                    width: parent.width
                    spacing: 6
                    visible: root.checking
                    Label { topPadding: 2; text: "Twice on the same day"; font.pixelSize: 12 }
                    Label {
                        width: parent.width; wrapMode: Text.Wrap; font.pixelSize: 11; color: Theme.faded
                        text: (root.extra === 0 ? "No day around this month has an event twice."
                                : "The same title at the same time in different rooms. Each day is looked at by itself."
                                  + (Store.calendarCombine ? " Each is shown once in the calendar." : ""))
                            + (root.copies ? " " + root.copies + " identical copies from your calendars are already shown once." : "")
                            + " Your calendar files are not changed."
                    }
                    IconButton {
                        visible: root.extra > 0 || Store.calendarCombine
                        outline: true
                        label: Store.calendarCombine ? "Show them separately" : "Combine within each day"
                        onClicked: { Store.calendarCombine = !Store.calendarCombine; Store.save(); }
                    }
                    Repeater {
                        model: root.checking ? root.repeats : []
                        Column {
                            id: twice
                            required property var modelData
                            width: parent.width
                            spacing: 3
                            Label {
                                topPadding: 4
                                text: Config.date(new Date(twice.modelData[0].date + "T12:00"), "dddd d MMMM") + " · " + twice.modelData.length + " entries"
                                font.pixelSize: 11
                            }
                            Repeater {
                                model: twice.modelData
                                Event { required property var modelData; event: modelData; onClicked: { root.chosen = modelData.date; root.checking = false; } }
                            }
                        }
                    }
                }
            }
        }
        // how far down the list one is
        Rectangle {
            visible: under.interactive
            anchors.right: parent.right
            y: under.visibleArea.yPosition * parent.height
            width: 3; height: under.visibleArea.heightRatio * parent.height; radius: Theme.round(1.5)
            color: Theme.alpha(Theme.ink, 0.35)
        }
    }
}
