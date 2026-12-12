import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.widgets

// The phone's text messages: the conversations, a search through them and the contacts, and one of them with
// a line to write in. The helper runs
// only while this is open, and nothing of what it says is kept afterwards.
Menu {
    id: menu
    menuWidth: 380

    readonly property string device: bar.menuArg?.device ?? "" // none: the helper picks the phone
    readonly property string from: bar.menuArg?.from ?? ""     // the menu this one was opened from
    property var chosen: null // the open conversation
    readonly property bool draft: chosen?.id.startsWith("new:") ?? false // nothing said with this number yet
    property var threads: []
    property var people: [] // the contacts, one for each number
    property string problem: ""
    property bool listed: false
    property bool more: false
    // A fixed height, so that the menu stays the same size from one conversation to the next.
    readonly property int space: Math.round(Math.max(240, Math.min(560, (bar.screen?.height ?? 1080) / (bar.k ?? 1) * 0.55)))

    title: chosen?.title ?? "Messages"
    back: chosen ? () => menu.leave() : from ? () => menu.bar.open(menu.from, menu.bar.menuCard, null) : null
    // Attachments and new groups are left to KDE Connect's own window.
    tools: [ IconButton { code: 0xEA99; onClicked: { Quickshell.execDetached(["kdeconnect-sms"].concat(menu.device ? ["--device", menu.device] : [])); menu.bar.close(); } } ]

    // Names are found however their accents are typed.
    function fold(text) { return text.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/\u0131/g, "i"); }
    readonly property string query: search.text.trim()
    // The conversations; while searching, those that match, then contacts not written to yet, then the number typed.
    readonly property var results: {
        if (!query) return threads;
        const words = fold(query).split(/\s+/);
        const numeric = /^[+\d\s()\/.-]+$/.test(query);
        const digits = query.replace(/\D/g, "");
        const part = digits.replace(/^0+/, ""); // 0660… also finds +43 660…
        const named = name => { const folded = fold(name); return words.every(w => folded.includes(w)); };
        const dialled = number => numeric && part.length >= 3 && number.includes(part);
        const found = threads.filter(t => named(t.title) || t.numbers.some(dialled));
        const written = new Set(threads.filter(t => !t.group).map(t => t.keys[0]));
        const others = people.filter(p => !written.has(p.key) && (named(p.name) || dialled(p.number))).slice(0, 30)
            .map(p => ({ id: "new:" + p.number, title: p.name, preview: "New message · " + p.number, when: 0, unread: false, group: false }));
        const out = found.concat(others);
        if (numeric && digits.length >= 3 && !out.length)
            out.push({ id: "new:" + (query.startsWith("+") ? "+" : "") + digits, title: query, preview: "New message to this number", when: 0, unread: false, group: false });
        return out;
    }
    onResultsChanged: sync(chats, results, "id")
    onQueryChanged: Qt.callLater(list.positionViewAtBeginning)

    function tell(command) { if (helper.running) helper.write(JSON.stringify(command) + "\n"); }
    function open(thread) {
        reply.clear(); // what was typed to one person never goes to another
        search.clear();
        said.clear();
        more = false;
        chosen = thread;
        tell({ open: thread.id });
        Qt.callLater(reply.grab);
    }
    function leave() {
        reply.clear();
        chosen = null;
        said.clear();
        tell({ open: null });
        forceActiveFocus();
    }
    function stamp(ms) {
        const when = new Date(ms), now = new Date();
        if (when.toDateString() === now.toDateString()) return Config.time(when);
        return Config.date(when, when.getFullYear() === now.getFullYear() ? "d MMM" : "d MMM yyyy");
    }
    // Changes a model in place, so that a list being read does not jump.
    function sync(model, items, key) {
        for (let i = 0; i < items.length; i++) {
            const id = items[i][key], json = JSON.stringify(items[i]);
            let at = i;
            while (at < model.count && model.get(at).id !== id) at++;
            if (at === model.count) { model.insert(i, { id: id, json: json }); continue; }
            if (at !== i) model.move(at, i, 1);
            if (model.get(i).json !== json) model.setProperty(i, "json", json);
        }
        if (model.count > items.length) model.remove(items.length, model.count - items.length);
    }
    function take(line) {
        let found;
        try { found = JSON.parse(line); }
        catch (e) { console.warn("Messages: the helper said something unreadable"); return; }
        if (found.problem !== undefined) problem = found.problem;
        else if (found.people) people = found.people;
        else if (found.became) {
            if (chosen?.id === found.became) chosen = { id: found.thread, title: chosen.title, group: false };
        } else if (found.threads) {
            threads = found.threads;
            listed = true;
        } else if (found.messages && found.thread === chosen?.id) {
            const follow = said.count === 0 || history.atYEnd;
            sync(said, found.messages, "key");
            more = found.more;
            if (follow) Qt.callLater(history.positionViewAtBeginning);
        }
    }

    ListModel { id: chats }
    ListModel { id: said }
    Process {
        id: helper
        running: true
        stdinEnabled: true
        command: ["/usr/bin/python3", "-I", Quickshell.shellDir + "/messages.py", menu.device]
        stdout: SplitParser { onRead: line => menu.take(line) }
        onExited: menu.problem = menu.problem || "The message helper stopped"
    }

    Label {
        width: parent.width
        visible: text !== ""
        wrapMode: Text.Wrap; font.pixelSize: 11
        color: menu.problem ? Theme.error : Theme.faded
        text: menu.problem || (!menu.listed ? "Asking the phone…" : menu.chosen || chats.count ? "" : menu.query ? "Nobody found" : "No messages yet")
    }

    Column {
        visible: !menu.chosen
        width: parent.width
        spacing: 6
        Field {
            id: search
            hint: "Search people or type a number"
            onEntered: { if (menu.results.length) menu.open(menu.results[0]); }
            onAbandoned: menu.forceActiveFocus()
        }
        ListView {
            id: list
            width: parent.width
            height: menu.space - search.height - parent.spacing
            clip: true
            spacing: 4
            boundsBehavior: Flickable.StopAtBounds
            model: chats
            delegate: Item {
                id: row
                required property string json
                readonly property var thread: JSON.parse(json)
                width: ListView.view.width
                height: 48
                Entry {
                    width: parent.width; height: parent.height
                    code: row.thread.group ? 0xEBF2 : row.thread.when ? 0xEAEF : 0xEB4D
                    title: row.thread.title
                    detail: row.thread.preview
                    mark: row.thread.unread ? Theme.primary : "transparent"
                    onClicked: menu.open(row.thread)
                    Label { visible: row.thread.when > 0; rightPadding: 4; text: menu.stamp(row.thread.when); font.pixelSize: 9; color: parent.parent.quiet }
                }
            }
        }
    }

    Column {
        visible: menu.chosen !== null
        width: parent.width
        spacing: 6
        ListView {
            id: history
            width: parent.width
            height: menu.space - reply.height - parent.spacing
            clip: true
            spacing: 6
            boundsBehavior: Flickable.StopAtBounds
            verticalLayoutDirection: ListView.BottomToTop // the newest stands at the bottom
            model: said
            footer: Item {
                width: history.width
                height: menu.more ? 34 : 0
                IconButton { visible: menu.more; anchors.horizontalCenter: parent.horizontalCenter; outline: true; label: "Older messages"; onClicked: menu.tell({ older: true }) }
            }
            delegate: Column {
                id: one
                required property string json
                readonly property var message: JSON.parse(json)
                readonly property bool bad: message.state === "failed" || message.state === "unconfirmed"
                readonly property string note: message.state === "sending" ? "Sending…" : message.state === "failed" ? "Not sent"
                    : message.state === "unconfirmed" ? "The phone has not confirmed this" : ""
                readonly property string words: message.text
                    + (message.files ? (message.text ? "\n" : "") + "[" + (message.files > 1 ? message.files + " attachments" : "attachment") + "]" : "")
                readonly property int widest: Math.floor(width * 0.82) - 20
                width: ListView.view.width
                spacing: 2
                Label { visible: text !== ""; x: 4; text: one.message.from; font.pixelSize: 10; color: Theme.faded }
                Rectangle {
                    x: one.message.mine ? one.width - width : 0
                    width: body.width + 20
                    height: body.height + 14
                    radius: Theme.round(11)
                    color: one.message.mine ? Theme.alpha(Theme.primary, 0.2) : Theme.soft
                    border.width: one.bad ? 1 : 0
                    border.color: Theme.error
                    Text { id: measure; visible: false; text: one.words; font: body.font; textFormat: Text.PlainText }
                    TextEdit {
                        id: body // can be selected and copied
                        x: 10; y: 7
                        width: Math.min(Math.ceil(measure.implicitWidth) + 1, one.widest)
                        text: one.words
                        textFormat: TextEdit.PlainText
                        wrapMode: TextEdit.Wrap
                        readOnly: true; selectByMouse: true
                        color: Theme.ink; selectionColor: Theme.primary; selectedTextColor: Theme.primaryInk
                        font.family: Theme.font; font.pixelSize: 12
                        renderType: TextEdit.QtRendering
                    }
                }
                Label {
                    x: one.message.mine ? one.width - width - 4 : 4
                    text: menu.stamp(one.message.when) + (one.note ? " · " + one.note : "")
                    font.pixelSize: 9
                    color: one.bad ? Theme.error : Theme.faded
                }
            }
        }
        Field {
            id: reply
            enabled: helper.running && (menu.draft || said.count > 0)
            hint: menu.draft ? "New message, then Enter" : "Reply, then Enter"
            onEntered: text => { menu.tell({ send: text, thread: menu.chosen.id }); history.positionViewAtBeginning(); }
            onAbandoned: menu.forceActiveFocus()
        }
    }
}
