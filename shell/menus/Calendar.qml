import QtQuick
import qs.core
import qs.widgets

// The month with its events, and where they come from: followed calendars, linked and imported files.
Menu {
    id: menu
    menuWidth: 360
    property string armed: "" // the imported file or followed calendar about to be removed
    property bool linking: false
    function ago(seconds) {
        const when = new Date(seconds * 1000);
        return (when.toDateString() === new Date().toDateString() ? "" : Config.date(when, "d MMM") + " ") + Config.time(when);
    }
    function short(path) { return path.startsWith(Config.home + "/") ? "~" + path.slice(Config.home.length) : path; }
    // fills the days of one calendar with colour
    component Fill: IconButton {
        property string calendar: ""
        readonly property bool on: sheet.filled(calendar)
        width: 24; height: 22
        code: on ? 0xF6A5 : 0xF59A
        tint: on ? Theme.blue : Theme.faded
        onClicked: sheet.fill(calendar)
    }

    Component.onCompleted: {
        Calendars.list();
        // opened on a day
        const day = typeof bar.menuArg === "string" ? bar.menuArg : "";
        if (!day) return;
        const now = new Date();
        sheet.shift = (Number(day.slice(0, 4)) - now.getFullYear()) * 12 + Number(day.slice(5, 7)) - 1 - now.getMonth();
        sheet.chosen = day;
    }
    Connections {
        target: Calendars
        function onTaken() { menu.linking = false; }
    }

    title: Config.date(sheet.month, "MMMM yyyy")
    tools: [
        IconButton { code: 0xEA7A; tint: sheet.checking ? Theme.primary : Theme.ink; onClicked: sheet.checking = !sheet.checking },
        IconButton { code: 0xEADE; tint: menu.linking ? Theme.primary : Theme.ink; onClicked: { menu.linking = !menu.linking; if (menu.linking) address.grab(); } },
        IconButton { code: 0xEC91; visible: sheet.dialog; onClicked: sheet.bring() },
        IconButton { code: 0xEA60; onClicked: sheet.shift-- },
        IconButton { code: 0xEA61; onClicked: sheet.shift++ }
    ]

    Field {
        id: address
        visible: menu.linking
        hint: "Paste the secret iCal address, Enter"
        onEntered: text => Calendars.follow(text)
        onAbandoned: menu.linking = false
    }
    Label {
        width: parent.width
        visible: menu.linking
        wrapMode: Text.Wrap; font.pixelSize: 10; color: Calendars.failure ? Theme.error : Theme.faded
        text: Calendars.busy ? "Fetching…" : Calendars.failure ? "Not added: " + Calendars.failure
            : "Google: calendar settings, your calendar, \"Integrate calendar\". Anyone with this address can read it."
    }

    // a fixed height under the grid, so that the menu stays the same size from month to month
    Month { id: sheet; bar: menu.bar; listHeight: Math.round(Math.max(160, Math.min(360, (menu.bar.screen?.height ?? 1080) / (menu.bar.k ?? 1) * 0.32))) }

    Repeater {
        model: Calendars.feeds
        Item {
            id: feed
            required property var modelData
            readonly property bool waiting: menu.armed === modelData.id
            width: parent.width
            height: words.implicitHeight + 8
            Column {
                id: words
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 76
                Label { width: parent.width; text: feed.waiting ? "Again to stop following" : feed.modelData.name; font.pixelSize: 11; color: feed.waiting ? Theme.error : Theme.ink }
                Label {
                    width: parent.width
                    wrapMode: Text.Wrap; font.pixelSize: 10
                    color: feed.modelData.error ? Theme.error : Theme.faded
                    text: feed.modelData.error ? "Not updated since " + menu.ago(feed.modelData.updated) + ": " + feed.modelData.error
                        : "Updated " + menu.ago(feed.modelData.updated)
                }
            }
            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                Fill { calendar: Calendars.kept + "/subscribed/" + feed.modelData.id + ".ics" }
                IconButton { width: 24; height: 22; code: 0xEB13; tint: Theme.faded; enabled: !Calendars.busy; onClicked: Calendars.refresh() }
                IconButton {
                    width: 24; height: 22
                    code: 0xEB41
                    tint: feed.waiting ? Theme.error : Theme.faded
                    onClicked: {
                        if (!feed.waiting) { menu.armed = feed.modelData.id; return; }
                        menu.armed = "";
                        Calendars.drop(feed.modelData.id);
                    }
                }
            }
        }
    }

    // The user's own files: named in the config, so there is nothing to remove here.
    Repeater {
        model: sheet.linked.concat(sheet.missing)
        Item {
            id: link
            required property string modelData
            readonly property bool gone: sheet.missing.includes(modelData)
            readonly property bool bad: gone || sheet.unread.includes(modelData.slice(modelData.lastIndexOf("/") + 1))
            width: parent.width
            height: named.implicitHeight
            Column {
                id: named
                width: parent.width - 28
                Label { width: parent.width; text: link.modelData.slice(link.modelData.lastIndexOf("/") + 1); font.pixelSize: 11 }
                Label {
                    width: parent.width
                    text: (link.gone ? "Not found: " : link.bad ? "Could not read, in " : "Linked from ")
                        + menu.short(link.gone ? link.modelData : link.modelData.slice(0, link.modelData.lastIndexOf("/")))
                    font.pixelSize: 10
                    color: link.bad ? Theme.error : Theme.faded
                    elide: Text.ElideMiddle
                }
            }
            Fill { anchors { right: parent.right; verticalCenter: parent.verticalCenter } visible: !link.gone; calendar: link.modelData }
        }
    }

    Repeater {
        model: sheet.imported
        Item {
            id: file
            required property string modelData
            readonly property bool waiting: menu.armed === modelData
            width: parent.width
            height: 22
            Label {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 52
                text: file.waiting ? "Again to remove " + file.modelData : file.modelData
                font.pixelSize: 10
                color: file.waiting ? Theme.error : Theme.faded
            }
            Fill { anchors { right: parent.right; rightMargin: 24; verticalCenter: parent.verticalCenter } calendar: Calendars.kept + "/" + file.modelData }
            IconButton {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                width: 22; height: 22
                code: 0xEB41
                tint: file.waiting ? Theme.error : Theme.faded
                onClicked: {
                    if (!file.waiting) { menu.armed = file.modelData; return; }
                    menu.armed = "";
                    sheet.forget(file.modelData);
                }
            }
        }
    }

    Row {
        spacing: 4
        Label { anchors.verticalCenter: parent.verticalCenter; rightPadding: 4; text: "Week starts on"; font.pixelSize: 11; color: Theme.faded }
        Repeater {
            model: [{ name: "monday", day: 1 }, { name: "sunday", day: 0 }, { name: "saturday", day: 6 }]
            IconButton {
                required property var modelData
                readonly property bool current: sheet.firstDay === modelData.day
                height: 24
                label: Qt.locale().dayName(modelData.day, Locale.ShortFormat)
                prominent: current
                outline: !current
                onClicked: { Store.calendarWeekStart = modelData.name; Store.save(); }
            }
        }
    }
}
