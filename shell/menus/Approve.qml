import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.widgets

// Asks about each download waiting for approval, one at a time.
//   Enter download · Tab take the first folder suggestion · Esc decide later
// Keys are ignored for a moment after something new appears, so an Enter meant for another window cannot
// approve a download by accident.
Menu {
    id: menu
    menuWidth: 460
    readonly property var item: Downloads.pending.find(p => !p.checking) ?? Downloads.pending[0] ?? null
    readonly property string gid: item?.gid ?? ""
    readonly property bool torrent: item?.source === "bt"
    readonly property var files: item?.files ?? []
    property var skipped: ({}) // file index -> true
    readonly property var chosen: files.filter(f => !skipped[f.index])
    property bool busy: false
    property bool live: false
    property var suggestions: []
    readonly property bool ready: item !== null && !item.checking && !busy && (files.length === 0 || chosen.length > 0)
    title: ""
    readonly property var categories: ({
        Documents: ["pdf", "doc", "docx", "ppt", "pptx", "xls", "xlsx", "odt", "ods", "odp", "odf", "txt", "rtf", "epub", "csv"],
        Compressed: ["zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz", "zst", "lz", "lzma", "cab"],
        Music: ["mp3", "aac", "wav", "ac3", "flac", "ogg", "oga", "opus", "m4a", "wma"],
        Video: ["mp4", "mkv", "webm", "avi", "mov", "m4v", "mpeg", "mpg", "wmv", "flv", "ts"],
        Programs: ["exe", "msi", "msix", "deb", "rpm", "dmg", "pkg", "iso", "img", "appimage", "apk", "xapk", "run", "flatpak", "jar"]
    })
    // A file saved to plain ~/Downloads goes to the folder for its type, if the user wants that.
    function suggestedDir() {
        const downloads = Config.home + "/Downloads";
        const extension = (item.name.toLowerCase().match(/\.([a-z0-9]+)$/) ?? [])[1];
        const kind = Object.keys(categories).find(k => categories[k].includes(extension));
        return Downloads.ui.sort_by_type !== false && kind && item.dir.replace(/\/+$/, "") === downloads ? downloads + "/" + kind : item.dir;
    }
    function fresh() {
        live = false;
        grace.restart();
        skipped = {};
        suggestions = [];
        Downloads.error = "";
        if (item) field.text = Downloads.pretty(suggestedDir());
        else if (!busy) Qt.callLater(bar.close);
    }
    onGidChanged: fresh()
    Component.onCompleted: { fresh(); field.forceActiveFocus(); }
    Timer { id: grace; interval: 700; onTriggered: menu.live = true }

    // The folder as the engine needs it: it is given on as it is, and a "~" or a name without a leading slash
    // would become a folder of that name in the home folder.
    function chosenDir() {
        const typed = Config.path(field.text.trim());
        if (!typed) return item.dir;
        return (typed.startsWith("/") ? typed : Config.home + "/" + typed).replace(/(.)\/+$/, "$1");
    }

    function approve() {
        if (!ready) return;
        const args = { gid: gid, dir: chosenDir() };
        if (files.length && chosen.length < files.length) args.select = chosen.map(f => f.index).join(",");
        busy = true;
        Downloads.command("approve", args, () => { menu.busy = false; if (!menu.item) menu.bar.close(); });
    }
    function reject() {
        if (!item || busy) return;
        busy = true;
        Downloads.command("reject", { gid: gid }, () => { menu.busy = false; if (!menu.item) menu.bar.close(); });
    }

    // Folders that complete what is typed.
    function complete() {
        const typed = Config.path(field.text), cut = typed.lastIndexOf("/");
        if (cut < 0) { suggestions = []; return; }
        find.running = false;
        find.command = ["find", "-L", typed.slice(0, cut) || "/", "-mindepth", "1", "-maxdepth", "1", "-type", "d", "-iname",
            typed.slice(cut + 1).replace(/[*?\[\]\\]/g, "\\$&") + "*", "-not", "-name", ".*"];
        find.running = true;
    }
    Process {
        id: find
        stdout: StdioCollector { onStreamFinished: menu.suggestions = text.split("\n").filter(d => d && d !== Config.path(field.text)).sort().slice(0, 4) }
    }
    function pick(dir) { field.text = Downloads.pretty(dir); suggestions = []; field.forceActiveFocus(); }

    component Note: Label { width: parent.width; font.pixelSize: 11; color: Theme.faded }

    // ---- what kind of thing is asking
    Item {
        width: parent.width; height: 40
        Rectangle {
            width: 40; height: 40; radius: Theme.round(10); color: Theme.alpha(Theme.primary, 0.16)
            Glyph { anchors.centerIn: parent; code: menu.item?.checking ? 0xF226 : menu.torrent ? 0xEAE3 : 0xEA96; size: 20; color: Theme.primary }
        }
        Column {
            x: 52; anchors.verticalCenter: parent.verticalCenter
            Label { text: menu.torrent ? "New torrent" : "New download"; font.pixelSize: 15; font.bold: true }
            Note { width: 260; text: !menu.item ? "" : menu.torrent ? (menu.item.checking ? (menu.item.peers ?? 0) + " peers" : menu.item.fileCount > 1 ? menu.item.fileCount + " files" : "BitTorrent") : "from " + menu.item.host }
        }
        Label { anchors { right: parent.right; verticalCenter: parent.verticalCenter } visible: Downloads.pending.length > 1; text: "1 of " + Downloads.pending.length; font.pixelSize: 11; font.bold: true; color: Theme.tertiary }
    }
    Rectangle {
        width: parent.width; height: card.implicitHeight + 24; radius: Theme.round(10); color: Theme.cell
        border.width: Theme.dotted ? 1 : 0; border.color: Theme.cellEdge
        Column {
            id: card
            x: 12; y: 12; width: parent.width - 24; spacing: 7
            Label { width: parent.width; text: !menu.item ? "" : menu.item.checking && menu.torrent ? "Waiting for the torrent's name and size" : menu.item.name; wrapMode: Text.WrapAnywhere; maximumLineCount: 3; font.pixelSize: 13; font.bold: true }
            Row {
                spacing: 6
                Glyph { anchors.verticalCenter: parent.verticalCenter; code: menu.item?.checking ? 0xF226 : 0xEA88; size: 13; color: Theme.faded }
                Label {
                    font.pixelSize: 12; color: Theme.faded
                    text: !menu.item ? "" : menu.item.checking ? (menu.torrent ? "Fetching torrent info…" : "Checking file size…") : menu.item.sizeUnknown ? "Size unknown" : Downloads.bytes(menu.item.size)
                }
            }
        }
    }

    // ---- which files of a torrent
    Item {
        width: parent.width; height: 28
        visible: menu.files.length > 0
        Note { width: parent.width - 100; anchors.verticalCenter: parent.verticalCenter; color: menu.chosen.length ? Theme.faded : Theme.error; text: "Files · " + menu.chosen.length + " of " + menu.files.length + " selected · " + Downloads.bytes(menu.chosen.reduce((sum, f) => sum + f.size, 0)) }
        Row {
            anchors.right: parent.right
            IconButton { label: "All"; onClicked: menu.skipped = ({}) }
            IconButton { label: "None"; onClicked: { const next = {}; menu.files.forEach(f => next[f.index] = true); menu.skipped = next; } }
        }
    }
    ListView {
        width: parent.width
        height: Math.min(contentHeight, 240)
        visible: menu.files.length > 0
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: menu.files.length
        delegate: Item {
            id: line
            required property int index
            readonly property var file: menu.files[index] ?? ({ path: "", size: 0, index: -1 })
            readonly property bool on: !menu.skipped[file.index]
            width: ListView.view.width; height: 28
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: { const next = Object.assign({}, menu.skipped); next[line.file.index] = line.on; menu.skipped = next; } }
            Rectangle {
                x: 8; anchors.verticalCenter: parent.verticalCenter; width: 32; height: 18; radius: Theme.round(9)
                color: line.on ? Theme.primary : Theme.soft
                Rectangle { x: line.on ? 16 : 2; y: 2; width: 14; height: 14; radius: Theme.round(7); color: line.on ? Theme.primaryInk : Theme.faded; Behavior on x { NumberAnimation { duration: 90 } } }
            }
            Label { x: 48; width: parent.width - x - bulk.width - 14; anchors.verticalCenter: parent.verticalCenter; text: line.file.path; elide: Text.ElideMiddle; font.pixelSize: 12; color: line.on ? Theme.ink : Theme.faded }
            Label { id: bulk; anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter } text: Downloads.bytes(line.file.size); font.pixelSize: 11; color: Theme.faded }
        }
    }

    // ---- where it goes
    Note { topPadding: 4; text: "Save to"; font.bold: true }
    Rectangle {
        width: parent.width; height: 34; radius: Theme.round(10); color: Theme.soft
        TextInput {
            id: field
            x: 11; width: parent.width - 22
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.ink; font.family: Theme.font; font.pixelSize: 12
            clip: true
            selectByMouse: true
            onTextEdited: menu.complete()
            Keys.onReturnPressed: if (menu.live) menu.approve()
            Keys.onEnterPressed: if (menu.live) menu.approve()
            Keys.onTabPressed: if (menu.suggestions.length) menu.pick(menu.suggestions[0])
            Keys.onEscapePressed: menu.bar.close()
        }
    }
    // Folders completing what is typed (Tab takes the first), otherwise the ones used lately.
    Column {
        width: parent.width
        spacing: 2
        visible: menu.suggestions.length > 0
        Repeater {
            model: ScriptModel { values: menu.suggestions }
            Rectangle {
                id: hint
                required property string modelData
                required property int index
                width: parent.width; height: 28; radius: Theme.round(8)
                color: Theme.alpha(Theme.ink, near.containsMouse ? 0.11 : 0.05)
                MouseArea { id: near; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: menu.pick(hint.modelData) }
                Glyph { x: 9; anchors.verticalCenter: parent.verticalCenter; code: 0xEAAD; size: 13; color: hint.index === 0 ? Theme.primary : Theme.faded }
                Label { x: 30; width: parent.width - 70; anchors.verticalCenter: parent.verticalCenter; text: Downloads.pretty(hint.modelData); font.pixelSize: 12 }
                Label { anchors { right: parent.right; rightMargin: 9; verticalCenter: parent.verticalCenter } visible: hint.index === 0; text: "Tab"; font.pixelSize: 10; color: Theme.primary }
            }
        }
    }
    Flow {
        width: parent.width
        spacing: 6
        visible: menu.suggestions.length === 0
        Repeater {
            model: ScriptModel { values: (Downloads.snap?.recentDirs ?? []).filter(d => d !== Config.path(field.text).replace(/\/+$/, "")).slice(0, 3) }
            IconButton { required property string modelData; code: 0xEBEA; label: Downloads.pretty(modelData); outline: true; onClicked: menu.pick(modelData) }
        }
    }
    Note { visible: Downloads.error !== ""; text: Downloads.error; color: Theme.error; wrapMode: Text.Wrap }
    Item {
        width: parent.width; height: 34
        Note { width: 180; anchors.verticalCenter: parent.verticalCenter; text: "Enter download · Esc later" }
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            spacing: 6
            IconButton { label: "Cancel"; enabled: menu.item !== null && !menu.busy; onClicked: menu.reject() }
            IconButton { code: 0xEA96; label: menu.busy ? "Starting…" : menu.item?.checking ? "Waiting…" : "Download"; prominent: true; enabled: menu.ready; onClicked: menu.approve() }
        }
    }
}
