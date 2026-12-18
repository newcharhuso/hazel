import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.widgets

// The download lists with every control the engine offers, and its settings.
Menu {
    id: menu
    title: configuring ? "Download settings" : "Downloads"
    menuWidth: 460
    property bool configuring: false
    property string confirming: "" // gid awaiting a second click, "*" for Clear
    property string linking: "" // gid being given a new link, "+" while adding one
    readonly property var net: Downloads.snap?.net ?? null
    readonly property int total: Downloads.pending.length + Downloads.active.length + Downloads.failed.length + Downloads.finished.length
    readonly property bool limited: (Downloads.snap?.speedLimit ?? 0) > 0

    titleCode: configuring ? 0 : 0xEA96
    tools: [
        Label {
            visible: !menu.configuring && text !== ""
            anchors.verticalCenter: parent.verticalCenter
            rightPadding: 4
            font.pixelSize: 12
            font.bold: true
            color: Downloads.engine && !Downloads.online ? Theme.tertiary : Theme.primary
            text: Downloads.engine && !Downloads.online ? (Downloads.snap.waitingFor ? "Waiting for " + Downloads.snap.waitingFor : "aria2 not running")
                : Downloads.speed > 0 ? Downloads.bytes(Downloads.speed) + "/s" : ""
        },
        Item {
            visible: !menu.configuring && Downloads.engine && Downloads.snap.sleepBlocked === true
            width: 22; height: 28
            Glyph { anchors.centerIn: parent; code: 0xF440; size: 15; color: Theme.tertiary }
        },
        IconButton {
            visible: !menu.configuring; code: 0xEAB1; prominent: menu.limited; enabled: Downloads.engine
            label: menu.limited ? "≤ " + Downloads.bytes(Downloads.snap.speedLimit) + "/s" : ""
            onClicked: Downloads.command("speed-limit")
        },
        IconButton { visible: !menu.configuring; code: 0xEB0B; prominent: menu.linking === "+"; enabled: Downloads.engine; onClicked: menu.linking = menu.linking === "+" ? "" : "+" },
        IconButton { code: menu.configuring ? 0xEA60 : 0xEB20; enabled: Downloads.snap !== null; onClicked: menu.configuring = !menu.configuring }
    ]

    // Seeing the list is seeing what finished.
    function opened() { Games.markSeen(); if (Downloads.engine) Downloads.command("opened"); }
    Component.onCompleted: { Downloads.error = ""; opened(); }
    readonly property int news: Downloads.unseen.length
    onNewsChanged: if (news > 0) opened()

    function eta(s) {
        if (!(s > 0)) return "";
        if (s < 60) return Math.round(s) + " s left";
        if (s < 3600) return Math.round(s / 60) + " min left";
        return Math.floor(s / 3600) + " h " + Math.round(s % 3600 / 60) + " min left";
    }
    function when(seconds) {
        const d = new Date(seconds * 1000);
        return d.toDateString() === new Date().toDateString() ? Config.time(d) : Config.date(d, "d MMM");
    }
    // A finished game's folder is opened as it is; the engine opens or shows its own files.
    function openPath(item, reveal) {
        if (item.game) { if (item.path) Quickshell.execDetached(["xdg-open", item.path]); }
        else Downloads.command(reveal ? "reveal" : "open", { path: item.path });
    }
    function byGid(list, gid) { return list.find(i => i.gid === gid) ?? ({ gid: gid, name: "", dir: "", done: 0, total: 0 }); }
    // Rows are kept by gid, so they survive the list being rewritten every second.
    function gids(list) { return list.map(i => i.gid); }
    function twice(gid, act) { if (confirming === gid) { confirming = ""; act(); } else confirming = gid; }

    component Heading: Label { topPadding: 4; font.pixelSize: 12; font.bold: true; color: Theme.faded }
    component Note: Label { width: parent.width; wrapMode: Text.Wrap; font.pixelSize: 12; color: Theme.faded }
    component Small: Label { font.pixelSize: 11; color: Theme.faded }
    component Box: Rectangle {
        default property alias content: inner.data
        width: parent.width
        height: inner.implicitHeight + 20
        radius: Theme.round(10)
        color: Theme.cell
        border.width: Theme.dotted ? 1 : 0; border.color: Theme.cellEdge
        Column { id: inner; x: 10; y: 10; width: parent.width - 20; spacing: 7 }
    }
    component Badge: Rectangle {
        property string text: ""
        width: word.implicitWidth + 12; height: 18; radius: Theme.round(6)
        color: Theme.alpha(Theme.tertiary, 0.18)
        Label { id: word; anchors.centerIn: parent; text: parent.text; font.pixelSize: 10; font.bold: true; color: Theme.tertiary }
    }
    // A question about something that cannot be taken back, with its answers.
    component Confirm: Rectangle {
        property string question: ""
        default property alias answers: row.data
        width: parent.width
        height: inside.implicitHeight + 16
        radius: Theme.round(8)
        color: Theme.alpha(Theme.error, 0.08)
        border.color: Theme.alpha(Theme.error, 0.35)
        Column {
            id: inside
            x: 10; y: 8; width: parent.width - 20; spacing: 8
            Label { width: parent.width; text: parent.parent.question; wrapMode: Text.Wrap; maximumLineCount: 2; font.pixelSize: 12 }
            Row { id: row; anchors.right: parent.right; spacing: 6 }
        }
    }
    component LinkField: Rectangle {
        id: link
        property string hint: ""
        signal entered(string url)
        width: parent.width; height: 32; radius: Theme.round(9); color: Theme.soft
        TextInput {
            id: input
            x: 10; width: parent.width - 20
            anchors.verticalCenter: parent.verticalCenter
            color: Theme.ink; font.family: Theme.font; font.pixelSize: 12
            clip: true
            selectByMouse: true
            onVisibleChanged: if (visible) forceActiveFocus(); else text = ""
            Component.onCompleted: if (visible) forceActiveFocus()
            onAccepted: if (text.trim()) link.entered(text.trim())
            Keys.onEscapePressed: menu.linking = ""
            Label { visible: input.text === ""; text: link.hint; font.pixelSize: 12; color: Theme.faded }
        }
    }

    // ---- state of the engine
    Box {
        visible: Downloads.installed && !Downloads.engine
        Note { text: "The download engine (downloadsd) isn't running."; color: Theme.error }
        IconButton { label: "Start it"; prominent: true; onClicked: Quickshell.execDetached(["systemctl", "--user", "start", "downloadsd"]) }
    }
    Box {
        visible: Games.hint
        Note { text: "Steam's progress here is an estimate and it can't be paused from here. For exact progress and pause buttons, turn on Steam's remote debugging (an empty file named .cef-enable-remote-debugging in ~/.steam/steam, then restart Steam). It only listens on this computer, but any program you run could then control Steam. This note is shown once." }
        IconButton { label: "Got it"; prominent: true; onClicked: Games.hintDone() }
    }
    Note { visible: Downloads.engine && !Downloads.online; text: Downloads.snap?.waitingFor ? "Waiting for " + Downloads.snap.waitingFor : "aria2 isn't answering"; color: Theme.error }
    Note { visible: Downloads.error !== ""; text: Downloads.error; color: Theme.error }

    // ---- settings
    Column {
        visible: menu.configuring
        width: parent.width
        spacing: 6
        Repeater {
            model: [
                { section: "", key: "notify_complete", title: "Notify when a download finishes", fallback: true },
                { section: "", key: "prevent_sleep", title: "Stay awake while downloading", fallback: true },
                { section: "ui", key: "prompt_sound", title: "Chime when asking for approval", fallback: true },
                { section: "ui", key: "sort_by_type", title: "Suggest a folder by file type", fallback: true },
                { section: "ui", key: "show_speed", title: "Show the speed on the sidebar", fallback: true },
                { section: "ui", key: "show_network", title: "Show network traffic", fallback: true },
                { section: "ui", key: "hide_when_idle", title: "Hide the button while idle", fallback: false },
                { section: "", key: "torrent_dht", title: "Torrents: DHT", fallback: true },
                { section: "", key: "torrent_pex", title: "Torrents: peer exchange", fallback: true },
                { section: "", key: "torrent_lpd", title: "Torrents: local peer discovery", fallback: false },
                { section: "", key: "public_trackers", title: "Torrents: add public trackers", fallback: true }
            ]
            Entry {
                required property var modelData
                readonly property bool on: (modelData.section === "ui" ? Downloads.ui : Downloads.settings)[modelData.key] ?? modelData.fallback
                height: 32
                code: on ? 0xEB28 : 0xEB2C
                title: modelData.title
                onClicked: Downloads.set(modelData.section, modelData.key, !on)
            }
        }
        Item {
            width: parent.width; height: 30
            readonly property real speed: Downloads.settings.speed_limit ?? 2
            Label { anchors.verticalCenter: parent.verticalCenter; text: "Speed limit when on"; font.pixelSize: 12 }
            Row {
                anchors.right: parent.right
                spacing: 4
                IconButton { code: 0xEAF2; onClicked: Downloads.set("", "speed_limit", Math.max(0.2, Math.round((parent.parent.speed - 0.2) * 10) / 10)) }
                Label { anchors.verticalCenter: parent.verticalCenter; text: parent.parent.speed.toFixed(1) + " MB/s"; font.pixelSize: 12 }
                IconButton { code: 0xEB0B; onClicked: Downloads.set("", "speed_limit", Math.round((parent.parent.speed + 0.2) * 10) / 10) }
            }
        }
        Heading { text: "Network interface (changing it restarts aria2)" }
        Repeater {
            model: ScriptModel { values: ["any"].concat(Downloads.snap?.interfaces ?? []) }
            Entry {
                required property string modelData
                height: 30
                code: 0xEB52
                title: modelData === "any" ? "Any" : modelData
                selected: Downloads.settings.network_interface === modelData
                onClicked: Downloads.set("", "network_interface", modelData)
            }
        }
    }

    // ---- the lists
    Column {
        visible: !menu.configuring
        width: parent.width
        spacing: 6

        LinkField { visible: menu.linking === "+"; hint: "Magnet, .torrent or URL, then Enter"; onEntered: url => { Downloads.command("add", { link: url }); menu.linking = ""; } }

        Note { visible: (Downloads.engine || !Downloads.installed) && menu.total === 0; text: "No downloads yet" }

        Heading { visible: Downloads.pending.length > 0; text: "Waiting for approval" }
        Repeater {
            model: ScriptModel { values: menu.gids(Downloads.pending) }
            Rectangle {
                id: waiting
                required property string modelData
                readonly property var item: menu.byGid(Downloads.pending, modelData)
                readonly property bool torrent: item.source === "bt"
                width: parent.width
                height: ask.implicitHeight + 20
                radius: Theme.round(10)
                color: Theme.alpha(Theme.tertiary, 0.12)
                border.color: Theme.alpha(Theme.tertiary, 0.4)
                Column {
                    id: ask
                    x: 10; y: 10; width: parent.width - 20; spacing: 7
                    Row {
                        spacing: 8
                        Glyph { code: waiting.item.checking ? 0xF226 : 0xEA96; size: 16; color: Theme.tertiary }
                        Label { width: ask.width - 24; text: waiting.item.name; font.pixelSize: 12; font.bold: true }
                    }
                    Small {
                        width: parent.width
                        text: waiting.item.checking ? (waiting.torrent ? "Fetching torrent info…  ·  " + (waiting.item.peers ?? 0) + " peers" : "Checking file size…  ·  " + waiting.item.host)
                            : waiting.torrent ? Downloads.bytes(waiting.item.size) + "  ·  torrent"
                            : (waiting.item.sizeUnknown ? "Size unknown" : Downloads.bytes(waiting.item.size)) + "  ·  " + waiting.item.host
                    }
                    Small { width: parent.width; text: "Save to " + Downloads.pretty(waiting.item.dir) }
                    Row {
                        anchors.right: parent.right
                        spacing: 8
                        IconButton { label: "Cancel"; onClicked: Downloads.command("reject", { gid: waiting.modelData }) }
                        IconButton { code: 0xEA96; label: "Review"; prominent: true; onClicked: menu.bar.openKind("approve") }
                    }
                }
            }
        }

        Heading { visible: Downloads.active.length > 0; text: "Downloading" }
        Repeater {
            model: ScriptModel { values: menu.gids(Downloads.active) }
            Box {
                id: row
                required property string modelData
                readonly property var item: menu.byGid(Downloads.active, modelData)
                readonly property real done: item.total > 0 ? Math.min(item.done / item.total, 1) : 0
                readonly property bool running: item.status === "active" || item.status === "connecting"
                readonly property bool torrent: item.torrent === true
                readonly property bool game: item.game !== undefined // Steam's or Heroic's: Steam only with its debug port on
                readonly property bool unknown: item.unknown === true // no progress is known
                readonly property color accent: running ? Theme.primary : Theme.faded
                function flip(what) { menu[what] = menu[what] === modelData ? "" : modelData; }
                Item {
                    width: parent.width; height: 28
                    Label { width: parent.width - trail.width - 8; anchors.verticalCenter: parent.verticalCenter; text: row.item.name; font.pixelSize: 12; font.bold: true }
                    Row {
                        id: trail
                        anchors.right: parent.right
                        spacing: 4
                        Label { anchors.verticalCenter: parent.verticalCenter; rightPadding: 2; visible: !row.unknown; text: Math.floor(row.done * 100) + "%"; font.pixelSize: 13; font.bold: true; color: row.accent }
                        Badge { anchors.verticalCenter: parent.verticalCenter; visible: row.torrent || row.game; text: row.game ? row.item.game : "Torrent" }
                        IconButton { code: 0xEA99; visible: row.item.game === "Steam" && row.item.control !== true; onClicked: Games.show(row.item) }
                        IconButton { visible: row.item.control === true && row.item.status === "waiting" && row.item.canMove !== false; code: 0xEA25; onClicked: Games.steer(row.item, "up") }
                        // Heroic pauses its queue as a whole, so only the one at its head has the button.
                        IconButton { visible: row.item.control === true && !(row.item.game === "Heroic" && row.item.status === "waiting"); code: row.item.status === "paused" ? 0xED46 : 0xED45; onClicked: Games.steer(row.item, row.item.status === "paused" ? "resume" : "pause") }
                        IconButton { code: 0xEB55; visible: row.item.control === true && row.item.game === "Heroic"; danger: menu.confirming === row.modelData; onClicked: row.flip("confirming") }
                        IconButton { visible: !row.game; code: row.running || row.item.status === "waiting" ? 0xED45 : 0xED46; onClicked: Downloads.command(row.item.status === "paused" ? "resume" : "pause", { gid: row.modelData }) }
                        IconButton { code: 0xEADE; visible: !row.torrent && !row.game; prominent: menu.linking === row.modelData; onClicked: row.flip("linking") }
                        IconButton { code: 0xEB55; visible: !row.torrent && !row.game; danger: menu.confirming === row.modelData; onClicked: row.flip("confirming") }
                    }
                }
                Level { visible: !row.unknown; width: parent.width; value: row.done; fill: row.accent }
                Item {
                    width: parent.width; height: 14
                    Small { id: amount; text: row.unknown ? (row.item.total > 0 ? Downloads.bytes(row.item.total) : "") : Downloads.bytes(row.item.done) + " / " + Downloads.bytes(row.item.total) }
                    Small {
                        anchors.right: parent.right
                        width: Math.min(implicitWidth, parent.width - amount.width - 8)
                        text: {
                            const i = row.item, left = menu.eta(i.eta), parts = [];
                            if (i.status === "paused") parts.push("Paused");
                            else if (i.status === "waiting") parts.push("Queued");
                            else if (i.status === "connecting") parts.push("Connecting…");
                            else if (row.game && !(i.speed > 0)) parts.push(i.phase || "Downloading");
                            else {
                                parts.push("↓ " + Downloads.bytes(i.speed) + (row.game && row.unknown ? " /s (est.)" : "/s"));
                                if (row.game && i.phase) parts.push(i.phase);
                                if (i.upSpeed > 0) parts.push("↑ " + Downloads.bytes(i.upSpeed) + "/s");
                                if (left) parts.push(left);
                            }
                            if (row.torrent) parts.push((i.peers ?? 0) + " peers");
                            return parts.join("  ·  ");
                        }
                    }
                }
                Item {
                    width: parent.width; height: 28
                    visible: row.torrent
                    Row {
                        spacing: 6
                        IconButton { code: 0xEA38; label: "Force"; outline: true; onClicked: Downloads.command("force", { gid: row.modelData }) }
                        IconButton { code: 0xEB13; label: "Recheck"; outline: true; onClicked: Downloads.command("recheck", { gid: row.modelData }) }
                        IconButton { code: 0xF1E9; label: "Announce"; outline: true; onClicked: Downloads.command("announce", { gid: row.modelData }) }
                    }
                    Row {
                        anchors.right: parent.right
                        spacing: 2
                        IconButton { code: 0xEA25; onClicked: Downloads.command("queue-up", { gid: row.modelData }) }
                        IconButton { code: 0xEA16; onClicked: Downloads.command("queue-down", { gid: row.modelData }) }
                        IconButton { code: 0xEB41; danger: menu.confirming === row.modelData; onClicked: row.flip("confirming") }
                    }
                }
                Confirm {
                    visible: menu.confirming === row.modelData && !row.game
                    question: (row.torrent ? "Remove “" : "Cancel “") + row.item.name + "”?"
                    IconButton { label: "Back"; onClicked: menu.confirming = "" }
                    IconButton { label: "Keep files"; outline: true; onClicked: { Downloads.command("cancel", { gid: row.modelData }); menu.confirming = ""; } }
                    IconButton { label: "Delete files too"; danger: true; onClicked: { Downloads.command("cancel", { gid: row.modelData, deleteFiles: true }); menu.confirming = ""; } }
                }
                Confirm {
                    visible: menu.confirming === row.modelData && row.game
                    question: "Remove “" + row.item.name + "” from Heroic's queue? What has been downloaded stays."
                    IconButton { label: "Back"; onClicked: menu.confirming = "" }
                    IconButton { label: "Remove"; danger: true; onClicked: { Games.steer(row.item, "remove"); menu.confirming = ""; } }
                }
                LinkField { visible: menu.linking === row.modelData; hint: "Paste the new download link, then Enter"; onEntered: url => { Downloads.command("link", { gid: row.modelData, link: url }); menu.linking = ""; } }
            }
        }

        Heading { visible: Downloads.failed.length > 0; text: "Failed" }
        Repeater {
            model: ScriptModel { values: menu.gids(Downloads.failed) }
            Rectangle {
                id: broken
                required property string modelData
                readonly property var item: menu.byGid(Downloads.failed, modelData)
                width: parent.width
                height: fault.implicitHeight + 12
                radius: Theme.round(8)
                color: Theme.alpha(Theme.error, 0.1)
                Column {
                    id: fault
                    x: 10; y: 6; width: parent.width - 16; spacing: 6
                    Item {
                        width: parent.width; height: 34
                        Glyph { anchors.verticalCenter: parent.verticalCenter; code: 0xEA06; size: 15; color: Theme.error }
                        Column {
                            x: 24; width: parent.width - x - acts.width - 8; anchors.verticalCenter: parent.verticalCenter
                            Label { width: parent.width; text: broken.item.name; font.pixelSize: 12 }
                            Small { width: parent.width; text: broken.item.error ?? "" }
                        }
                        Row {
                            id: acts
                            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                            spacing: 2
                            IconButton { code: 0xEB13; onClicked: Downloads.command("retry", { gid: broken.modelData }) }
                            IconButton { code: 0xEADE; visible: broken.item.torrent !== true; prominent: menu.linking === broken.modelData; onClicked: menu.linking = menu.linking === broken.modelData ? "" : broken.modelData }
                            IconButton { code: 0xEB55; danger: menu.confirming === broken.modelData; onClicked: menu.confirming = menu.confirming === broken.modelData ? "" : broken.modelData }
                        }
                    }
                    Confirm {
                        visible: menu.confirming === broken.modelData
                        question: "Remove “" + broken.item.name + "”?"
                        IconButton { label: "Back"; onClicked: menu.confirming = "" }
                        IconButton { label: "Remove"; outline: true; onClicked: { Downloads.command("cancel", { gid: broken.modelData }); menu.confirming = ""; } }
                        IconButton { label: "Trash the file too"; danger: true; onClicked: { Downloads.command("cancel", { gid: broken.modelData, deleteFiles: true }); menu.confirming = ""; } }
                    }
                    LinkField { visible: menu.linking === broken.modelData; hint: "Paste the new download link, then Enter"; onEntered: url => { Downloads.command("retry", { gid: broken.modelData, link: url }); menu.linking = ""; } }
                }
            }
        }

        Item {
            width: parent.width; height: 28
            visible: Downloads.finished.length > 0
            Heading { anchors.verticalCenter: parent.verticalCenter; topPadding: 0; text: "Completed" }
            IconButton { anchors.right: parent.right; label: "Clear"; onClicked: menu.confirming = menu.confirming === "*" ? "" : "*" }
        }
        Confirm {
            visible: menu.confirming === "*"
            question: "Clear the completed list? Files stay where they are."
            IconButton { label: "Cancel"; onClicked: menu.confirming = "" }
            IconButton { label: "Clear"; danger: true; onClicked: { Downloads.command("clear"); menu.confirming = ""; } }
        }
        Repeater {
            model: ScriptModel { values: menu.gids(Downloads.finished) }
            Column {
                id: done
                required property string modelData
                readonly property var item: menu.byGid(Downloads.finished, modelData)
                width: parent.width
                spacing: 4
                Rectangle {
                    width: parent.width; height: 42; radius: Theme.round(8)
                    color: over.containsMouse ? Theme.soft : "transparent"
                    MouseArea { id: over; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: { menu.openPath(done.item); menu.bar.close(); } }
                    Glyph { x: 10; anchors.verticalCenter: parent.verticalCenter; code: 0xEA67; size: 15; color: Theme.primary }
                    Column {
                        x: 34; width: parent.width - x - ends.width - 12; anchors.verticalCenter: parent.verticalCenter; spacing: 1
                        Label { width: parent.width; text: done.item.name; font.pixelSize: 12 }
                        Small { width: parent.width; text: Downloads.bytes(done.item.size) + "  ·  " + (done.item.game ? done.item.game + "  ·  " : "") + menu.when(done.item.time) }
                    }
                    Row {
                        id: ends
                        anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                        spacing: 2
                        IconButton { code: 0xEAAD; onClicked: { menu.openPath(done.item, true); menu.bar.close(); } }
                        IconButton { code: 0xEB55; danger: menu.confirming === done.modelData; onClicked: menu.confirming = menu.confirming === done.modelData ? "" : done.modelData }
                    }
                }
                Confirm {
                    visible: menu.confirming === done.modelData
                    question: "Remove “" + done.item.name + "” from the list?"
                    IconButton { label: "Cancel"; onClicked: menu.confirming = "" }
                    IconButton { label: "Remove"; outline: true; onClicked: { Downloads.command("remove", { gid: done.modelData }); menu.confirming = ""; } }
                    IconButton { visible: done.item.game === undefined; label: "Also trash the file"; danger: true; onClicked: { Downloads.command("trash", { gid: done.modelData }); menu.confirming = ""; } }
                }
            }
        }

        // Live traffic of the whole system: a minute of bars, download above the line and upload below.
        Rectangle {
            visible: menu.net !== null && Downloads.engine && Downloads.ui.show_network !== false
            width: parent.width; height: 52; radius: Theme.round(8)
            color: Theme.cell
            border.width: Theme.dotted ? 1 : 0; border.color: Theme.cellEdge
            Row {
                x: 8; y: 7; spacing: 4
                Glyph { anchors.verticalCenter: parent.verticalCenter; code: 0xEA16; size: 12; color: Theme.primary }
                Label { width: 80; text: Downloads.bytes(menu.net?.rx) + "/s"; font.pixelSize: 11; font.bold: true }
                Glyph { anchors.verticalCenter: parent.verticalCenter; code: 0xEA25; size: 12; color: Theme.tertiary }
                Label { text: Downloads.bytes(menu.net?.tx) + "/s"; font.pixelSize: 11; font.bold: true }
            }
            Small { anchors { right: parent.right; rightMargin: 8 } y: 8; font.pixelSize: 10; text: (menu.net?.interfaces ?? []).join(", ") || "offline" }
            Canvas {
                id: graph
                x: 8; y: 25; width: parent.width - 16; height: 22
                readonly property var history: menu.net?.history ?? []
                onHistoryChanged: requestPaint()
                onWidthChanged: requestPaint()
                onPaint: {
                    const c = getContext("2d");
                    c.reset();
                    const peak = Math.max(1, ...history.map(p => Math.max(p[0], p[1])));
                    const step = width / 60;
                    for (let n = 0; n < 60; n++) {
                        const p = history[history.length - 60 + n] ?? [0, 0];
                        const down = p[0] > 0 ? Math.max(1, Math.round(p[0] / peak * 10)) : 0;
                        const up = p[1] > 0 ? Math.max(1, Math.round(p[1] / peak * 10)) : 0;
                        c.fillStyle = Theme.alpha(Theme.primary, 0.75);
                        c.fillRect(n * step, 11 - down, step - 2, down);
                        c.fillStyle = Theme.alpha(Theme.tertiary, 0.75);
                        c.fillRect(n * step, 12, step - 2, up);
                    }
                }
            }
        }
    }
}
