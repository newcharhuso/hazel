import QtQuick
import Quickshell
import Quickshell.Io
import qs.core
import qs.widgets

// The sidebar's settings. What is chosen here is saved apart from config.json and wins over it.
Menu {
    id: menu
    title: "Settings"
    titleCode: 0xEB20
    menuWidth: 440
    property string page: "layout"
    property bool sure: false // asked once to reset
    property bool forgetting: false // asked once to forget the start counts
    property string complaint: "" // why the last typed value was not taken
    onPageChanged: { complaint = ""; sure = false; forgetting = false; view.contentY = 0; }
    // Counted by the bar, which would otherwise close its menu when the width is changed here.
    Component.onCompleted: bar.configuring++
    Component.onDestruction: bar.configuring--

    // Typed paths are only taken once they are what they claim to be.
    property var pending: null
    function check(test, path, taken, refusal) {
        if (checker.running) return;
        pending = { taken: taken, refusal: refusal };
        checker.exec(["test", test, Config.path(path)]);
    }
    Process {
        id: checker
        onExited: code => {
            menu.complaint = code === 0 ? "" : menu.pending.refusal;
            if (code === 0) menu.pending.taken();
        }
    }

    component Heading: Label { topPadding: 8; font.pixelSize: 12; font.capitalization: Theme.dotted || Theme.own ? Font.AllUppercase : Font.MixedCase; font.letterSpacing: Theme.own ? 1.5 : 0 }
    component Note: Label {
        width: parent.width; wrapMode: Text.Wrap; font.pixelSize: 11; color: Theme.faded
        visible: text !== ""
    }
    // One of a few.
    component Choice: Item {
        id: choice
        property string title: ""
        property var options: [] // { label, value }
        property var current
        signal picked(var value)
        readonly property bool under: heading.implicitWidth + chips.implicitWidth + 10 > width
        width: parent.width
        height: under ? 48 : 28
        Label { id: heading; y: choice.under ? 2 : (28 - height) / 2; text: choice.title; font.pixelSize: 12; color: Theme.faded }
        Row {
            id: chips
            anchors.right: parent.right
            y: choice.under ? 22 : 2
            spacing: 4
            Repeater {
                model: choice.options
                IconButton {
                    required property var modelData
                    height: 24
                    label: modelData.label
                    prominent: choice.current === modelData.value
                    outline: !prominent
                    onClicked: choice.picked(modelData.value)
                }
            }
        }
    }
    // A value moved along a list.
    component Stepper: Item {
        id: stepper
        property string title: ""
        property var steps: []
        property real current: 0
        property string shown: ""
        signal picked(real value)
        function next(way) {
            const found = way > 0 ? steps.find(v => v > current + 0.001) : steps.slice().reverse().find(v => v < current - 0.001);
            return found ?? current;
        }
        width: parent.width
        height: 28
        Label { anchors.verticalCenter: parent.verticalCenter; width: parent.width - 150; text: stepper.title; font.pixelSize: 12; color: Theme.faded }
        Row {
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
            IconButton { code: 0xEAF2; enabled: stepper.next(-1) !== stepper.current; onClicked: stepper.picked(stepper.next(-1)) }
            Label { anchors.verticalCenter: parent.verticalCenter; width: 92; horizontalAlignment: Text.AlignHCenter; text: stepper.shown; font.pixelSize: 12 }
            IconButton { code: 0xEB0B; enabled: stepper.next(1) !== stepper.current; onClicked: stepper.picked(stepper.next(1)) }
        }
    }
    // A list entry that can be taken out.
    component Removable: Entry {
        id: kept
        signal removed
        IconButton { width: 24; height: 22; code: 0xEB41; tint: Theme.faded; onClicked: kept.removed() }
    }

    Flow {
        width: parent.width
        spacing: 4
        Repeater {
            model: [{ label: "Layout", value: "layout" }, { label: "Look", value: "look" }, { label: "Time & places", value: "data" }, { label: "Behaviour", value: "act" }]
            IconButton {
                required property var modelData
                label: modelData.label
                prominent: menu.page === modelData.value
                outline: !prominent
                onClicked: menu.page = modelData.value
            }
        }
    }
    Note { text: Config.failure; color: Theme.error }

    // ---- layout
    Column {
        width: parent.width
        spacing: 6
        visible: menu.page === "layout"
        Heading { text: "Sidebar" }
        Choice {
            title: "Width"
            options: [{ label: "By windows", value: "auto" }, { label: "Wide", value: "full" }, { label: "Narrow", value: "narrow" }]
            current: ["full", "narrow"].includes(Config.values.view) ? Config.values.view : "auto"
            onPicked: v => Config.set("view", v)
        }
        Choice {
            title: "Screen edge"
            options: [{ label: "Left", value: "left" }, { label: "Right", value: "right" }]
            current: Config.values.side === "right" ? "right" : "left"
            onPicked: v => Config.set("side", v)
        }
        Choice {
            title: "Notification popups"
            options: [{ label: "With the bar", value: "auto" }, { label: "Left", value: "left" }, { label: "Right", value: "right" }]
            current: ["left", "right"].includes(Config.values.popups) ? Config.values.popups : "auto"
            onPicked: v => Config.set("popups", v)
        }
        Repeater {
            model: [
                { group: "top", title: "Cards at the top" },
                { group: "middle", title: "In the middle, as room allows" },
                { group: "bottom", title: "Cards at the bottom" }
            ]
            Column {
                id: section
                required property var modelData
                readonly property var list: Arrangement.now[modelData.group]
                width: parent.width
                spacing: 3
                Heading { text: section.modelData.title }
                Repeater {
                    model: section.list
                    Entry {
                        id: item
                        required property string modelData
                        required property int index
                        readonly property bool off: Arrangement.hidden(modelData)
                        height: 32
                        title: Arrangement.titles[modelData] + (off ? " (hidden)" : "")
                        opacity: off ? 0.6 : 1
                        IconButton { width: 24; height: 22; code: 0xEA62; enabled: item.index > 0; onClicked: Arrangement.move(section.modelData.group, item.modelData, -1) }
                        IconButton { width: 24; height: 22; code: 0xEA5F; enabled: item.index < section.list.length - 1; onClicked: Arrangement.move(section.modelData.group, item.modelData, 1) }
                        IconButton {
                            width: 24; height: 22
                            visible: section.modelData.group !== "middle"
                            code: section.modelData.group === "top" ? 0xEC88 : 0xEC8B // to the other end
                            onClicked: Arrangement.cross(section.modelData.group, item.modelData)
                        }
                        IconButton {
                            width: 24; height: 22
                            readonly property bool on: Arrangement.priority(item.modelData)
                            code: on ? 0xF6A6 : 0xEB2E // keeps its full size while others slim to make room
                            prominent: on
                            onClicked: Arrangement.togglePriority(item.modelData)
                        }
                        IconButton {
                            width: 24; height: 22
                            readonly property bool on: Arrangement.forcedSlim(item.modelData)
                            code: 0xEA29 // always slim
                            prominent: on
                            onClicked: Arrangement.toggleSlim(item.modelData)
                        }
                        IconButton {
                            width: 24; height: 22
                            code: item.off ? 0xECF0 : 0xEA9A
                            enabled: item.modelData !== "controls"
                            onClicked: Arrangement.toggle(item.modelData)
                        }
                    }
                }
            }
        }
        Switch {
            title: "Slim cards when the screen is short"
            detail: "Smaller versions make room, starting with cards you have not starred"
            on: Config.values.autoSlim !== false
            onClicked: Config.set("autoSlim", !on)
        }
        Note { text: "Star a card to keep it full while others slim first. The arrows button keeps a card slim always. Hide, move and the rest work as before." }
        Switch {
            title: "Tray shows programs in the dock too"
            detail: "Off: only on their dock icon's menu"
            on: Config.values.trayOfDocked !== false
            onClicked: Config.set("trayOfDocked", !on)
        }
        Note { text: "Some cards also need something to show, or enough height: the tray, media and the middle ones. The narrow bar keeps its own middle." }
        IconButton { outline: true; label: "Usual arrangement"; onClicked: Config.unset("layout") }
    }

    // ---- look
    Column {
        width: parent.width
        spacing: 6
        visible: menu.page === "look"
        Heading { text: "Surfaces" }
        Note { visible: Theme.own; text: Theme.theme + " keeps its own corners, surfaces and highlight." }
        Item {
            visible: !Theme.own
            width: parent.width
            height: 24
            Label { anchors.verticalCenter: parent.verticalCenter; text: "Solidness"; font.pixelSize: 12; color: Theme.faded }
            Level {
                x: 130; width: parent.width - 130 - 48
                anchors.verticalCenter: parent.verticalCenter
                adjustable: true
                value: (Theme.solid - 0.2) / 0.8
                onMoved: v => Config.set("opacity", Math.round((0.2 + v * 0.8) * 100) / 100)
            }
            Label { anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: Math.round(Theme.solid * 100) + "%"; font.pixelSize: 12 }
        }
        Stepper {
            visible: !Theme.own
            title: "Corner rounding"
            steps: [4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24, 28]
            current: Theme.radius
            shown: Theme.radius + " px"
            onPicked: v => Config.set("radius", v)
        }
        Heading { text: "Theme" }
        Flow {
            width: parent.width
            spacing: 6
            Repeater {
                model: Theme.themes
                IconButton { required property string modelData; height: 26; label: modelData; prominent: Theme.theme === modelData; outline: !prominent; onClicked: Config.set("theme", modelData) }
            }
        }
        Choice {
            visible: Theme.modes
            title: "Mode"
            options: [{ label: "Light", value: "light" }, { label: "Dark", value: "dark" }]
            current: Theme.mode
            onPicked: v => Config.set("themeMode", v)
        }
        Switch {
            title: "Terminals follow the theme"
            detail: "Writes kitty's colours to ~/.local/state/hazel/kitty.conf and reloads kitty"
            on: Config.values.terminalTheme === true
            onClicked: Config.set("terminalTheme", !on)
        }
        Switch {
            title: "Windows follow the theme"
            detail: "Borders in every theme, square corners and shadows in NieR and Phantom"
            on: Config.values.windowTheme === true
            onClicked: Config.set("windowTheme", !on)
        }
        Switch {
            title: "Activate Linux"
            detail: "A joke watermark in the corner, like an unactivated Windows"
            on: Config.values.activateLinux === true
            onClicked: Config.set("activateLinux", !on)
        }
        Switch {
            title: "Solid icons"
            detail: "Material icons like Nothing's Quick Settings, instead of thin lines"
            on: Theme.solidIcons
            onClicked: Config.set("solidIcons", !on)
        }
        Switch {
            visible: !Theme.own
            title: "Dotted notebook cards"
            detail: "A faint grid of dots on the cards"
            on: Config.values.dotGrid === true
            onClicked: Config.set("dotGrid", !on)
        }
        Heading { visible: !Theme.own; text: "Highlight colour" }
        Flow {
            visible: !Theme.own
            width: parent.width
            spacing: 6
            IconButton { height: 26; label: "Palette"; prominent: Theme.accent === ""; outline: !prominent; onClicked: Config.set("accent", "") }
            Repeater {
                model: ["#d71921", "#f3798c", "#ff9f67", "#f9e2af", "#cef058", "#94e2d5", "#89b4fa", "#cba6f7"]
                Rectangle {
                    required property string modelData
                    width: 26; height: 26; radius: Theme.round(13)
                    color: modelData
                    border.width: Theme.accent.toLowerCase() === modelData ? 3 : 0
                    border.color: Theme.ink
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Config.set("accent", parent.modelData) }
                }
            }
        }
        Field {
            visible: !Theme.own
            hint: "Another colour as #rrggbb, Enter"
            onEntered: text => {
                const ok = /^#[0-9a-fA-F]{6}$/.test(text);
                menu.complaint = ok ? "" : "A colour is written as # and six digits or letters a to f.";
                if (ok) Config.set("accent", text);
            }
        }
        Heading { text: "Text and size" }
        Note { text: "Font: " + Theme.font }
        Field {
            hint: "Name of an installed font, Enter"
            onEntered: text => {
                const found = Theme.families.find(f => f.toLowerCase() === text.toLowerCase());
                menu.complaint = found ? "" : "No installed font is called \"" + text + "\".";
                if (found) Config.set("font", found);
            }
        }
        IconButton { visible: Theme.font !== Theme.standardFont; outline: true; label: "Usual font"; onClicked: Config.set("font", "") }
        Repeater {
            model: Displays.names
            Stepper {
                id: size
                required property string modelData
                readonly property real set: Number(Config.scale[modelData]) || 0 // 0: from the screen's height
                title: "Size on " + Displays.title(modelData)
                steps: [0, 0.8, 0.85, 0.9, 0.95, 1, 1.05, 1.1, 1.15, 1.2, 1.25, 1.3, 1.4, 1.5, 1.6, 1.8]
                current: set
                shown: set ? Math.round(set * 100) + "%" : "Automatic"
                onPicked: v => {
                    const all = Object.assign({}, Config.scale);
                    if (v) all[modelData] = v;
                    else delete all[modelData];
                    Config.set("scale", all);
                }
            }
        }
        Switch {
            title: "Sharper small text"
            detail: "On screens near 100% scale"
            on: Config.values.supersample !== false
            onClicked: Config.set("supersample", !on)
        }
        Note { text: menu.complaint; color: Theme.error }
    }

    // ---- time & places
    Column {
        id: places
        width: parent.width
        spacing: 6
        visible: menu.page === "data"
        readonly property var linked: Config.values.calendars ?? []
        readonly property var kinds: Config.values.calendarKinds ?? []
        property string colour: "#cba6f7" // for the next kind of day

        Heading { text: "Clock and calendar" }
        Choice {
            title: "Clock"
            options: [{ label: "As the system", value: "auto" }, { label: "24 h", value: "24" }, { label: "12 h", value: "12" }]
            current: ["24", "12"].includes(Config.values.clock) ? Config.values.clock : "auto"
            onPicked: v => Config.set("clock", v)
        }
        Note { text: "The lock screen takes its clock from config.json only." }
        Choice {
            readonly property string named: String(Store.calendarWeekStart || (Config.values.weekStart ?? "")).toLowerCase()
            title: "Week starts on"
            options: [{ label: Qt.locale().dayName(1, Locale.ShortFormat), value: 1 }, { label: Qt.locale().dayName(0, Locale.ShortFormat), value: 0 }, { label: Qt.locale().dayName(6, Locale.ShortFormat), value: 6 }]
            current: { const at = ["sunday", "monday", "tuesday", "wednesday", "thursday", "friday", "saturday"].indexOf(named); return at >= 0 ? at : Qt.locale().firstDayOfWeek % 7; }
            onPicked: v => { Store.calendarWeekStart = ({ 1: "monday", 0: "sunday", 6: "saturday" })[v]; Store.save(); }
        }
        Switch {
            title: "Combine same-time entries"
            detail: "When only the room differs"
            on: Store.calendarCombine
            onClicked: { Store.calendarCombine = !Store.calendarCombine; Store.save(); }
        }
        Stepper {
            readonly property real minutes: Math.max(5, Number(Config.values.calendarRefresh) || 30)
            title: "Calendar updates"
            steps: [5, 10, 15, 30, 60, 120, 360, 720]
            current: minutes
            shown: minutes < 60 ? "every " + minutes + " min" : "every " + minutes / 60 + " h"
            onPicked: v => Config.set("calendarRefresh", v)
        }

        Heading { text: "Linked calendar files and folders" }
        Repeater {
            model: places.linked
            Removable {
                required property string modelData
                required property int index
                height: 32
                title: modelData
                onRemoved: Config.set("calendars", places.linked.filter((p, i) => i !== index))
            }
        }
        Field {
            hint: "Path of an .ics file or folder, Enter"
            onEntered: text => menu.check("-e", text, () => Config.set("calendars", places.linked.filter(p => p !== text).concat([text])), "There is nothing at " + text + ".")
        }

        Heading { text: "Colours for kinds of days" }
        Note { text: "Holidays and birthdays are coloured already. A word found in an event's title or categories gives its day your colour." }
        Repeater {
            model: places.kinds
            Removable {
                required property var modelData
                required property int index
                height: 32
                title: modelData.match ?? ""
                mark: modelData.color ?? "transparent"
                onRemoved: Config.set("calendarKinds", places.kinds.filter((k, i) => i !== index))
            }
        }
        Row {
            spacing: 6
            Repeater {
                model: ["#cba6f7", "#89b4fa", "#94e2d5", "#f9e2af", "#ff9f67", "#f5c2e7"]
                Rectangle {
                    required property string modelData
                    width: 22; height: 22; radius: Theme.round(11)
                    color: modelData
                    border.width: places.colour === modelData ? 3 : 0
                    border.color: Theme.ink
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: places.colour = parent.modelData }
                }
            }
        }
        Field {
            hint: "Word to look for, in the colour above, Enter"
            onEntered: text => {
                try { new RegExp(text, "i"); }
                catch (e) { menu.complaint = "That is not a valid pattern."; return; }
                menu.complaint = "";
                Config.set("calendarKinds", places.kinds.concat([{ match: text, color: places.colour }]));
            }
        }

        Heading { text: "Weather" }
        WeatherSetup { width: parent.width }

        Heading { text: "Wallpaper folder" }
        Note { text: Config.values.wallpaperDir || "Beside the configured wallpaper, else ~/Pictures/Wallpapers" }
        Field { hint: "Path of a folder, Enter"; onEntered: text => menu.check("-d", text, () => Config.set("wallpaperDir", text), "There is no folder at " + text + ".") }
        Note { text: menu.complaint; color: Theme.error }
    }

    // ---- behaviour
    Column {
        width: parent.width
        spacing: 6
        visible: menu.page === "act"
        IdleTimes { width: parent.width }
        Heading { text: "Volume" }
        Switch { title: "Stop at 100% before going past"; on: Config.values.volumeStop !== false; onClicked: Config.set("volumeStop", !on) }
        Switch { title: "Volume and brightness popup"; on: Config.values.osd !== false; onClicked: Config.set("osd", !on) }
        Switch { title: "Keyboard layout popup"; detail: "When the layout changes"; on: Config.values.layoutPopup !== false; onClicked: Config.set("layoutPopup", !on) }
        Heading { text: "App launcher" }
        Choice {
            title: "Order"
            options: [{ label: "Most used", value: "used" }, { label: "By name", value: "name" }]
            current: Config.values.launcherSort === "name" ? "name" : "used"
            onPicked: v => Config.set("launcherSort", v)
        }
        Switch { title: "Pinned apps on top"; on: Config.values.launcherPins !== false; onClicked: Config.set("launcherPins", !on) }
        IconButton {
            visible: Object.keys(Store.launches).length > 0
            outline: !menu.forgetting
            danger: menu.forgetting
            label: menu.forgetting ? "Again to forget which apps are used most" : "Start counting use afresh"
            onClicked: {
                if (!menu.forgetting) { menu.forgetting = true; return; }
                menu.forgetting = false;
                Store.launches = ({});
                Store.save();
            }
        }
        Heading { text: "Downloads" }
        Switch {
            title: "Steam and Heroic in the list"
            detail: "Watched only; Steam cannot be paused from here"
            on: Config.values.gameDownloads !== false
            onClicked: Config.set("gameDownloads", !on)
        }
        Switch {
            title: "Tell the phone when one finishes"
            detail: "Through KDE Connect, once the phone is reachable"
            on: Config.values.phoneDownloads !== false
            onClicked: Config.set("phoneDownloads", !on)
        }
        Heading { text: "Window switcher" }
        Switch { title: "Super+Tab switcher"; detail: "Hold Super and press Tab; let go to pick"; on: Config.values.switcher !== false; onClicked: Config.set("switcher", !on) }
        Switch { title: "Window previews"; detail: "A picture of each window; one on another workspace may show only its icon"; on: Config.values.switcherPreview === true; onClicked: Config.set("switcherPreview", !on) }
        Switch { title: "Windows of every workspace"; detail: "Off: only those of the workspace you are on"; on: Config.values.switcherAll !== false; onClicked: Config.set("switcherAll", !on) }
        Switch { title: "Media: ignore browsers"; detail: "Leave out what plays in a web browser"; on: Config.values.mediaIgnoreBrowsers === true; onClicked: Config.set("mediaIgnoreBrowsers", !on) }
        Heading { text: "Touchpad" }
        Switch {
            title: "Edge gestures"
            detail: Edgepad.trouble || "Left: volume (tap: mute). Right: brightness. Bottom: windows. Top: swipe for tracks"
            on: Edgepad.enabled
            onClicked: Config.set("edgeGestures", !on)
        }
        Heading { text: "Interruptions" }
        Switch { title: "Do Not Disturb"; on: Store.dnd; onClicked: { Store.dnd = !Store.dnd; Store.save(); } }
        Switch {
            title: "Password prompts"
            detail: "Polkit agent; off if another runs"
            on: Config.values.polkit !== false
            onClicked: Config.set("polkit", !on)
        }
        Heading { text: "Lock screen" }
        Note { text: "Restart and shut down there ask for the password, and the password cells blink to say so." }
        Choice {
            title: "Blinks"
            options: [{ label: "Off", value: 0 }, { label: "1", value: 1 }, { label: "2", value: 2 }, { label: "3", value: 3 }]
            current: Config.values.lockBlinks ?? 2
            onPicked: v => Config.set("lockBlinks", v)
        }
        Row {
            spacing: 6
            Repeater {
                model: ["#cba6f7", "#89b4fa", "#94e2d5", "#f9e2af", "#ff9f67", "#f5c2e7"]
                Rectangle {
                    required property string modelData
                    width: 22; height: 22; radius: Theme.round(11)
                    color: modelData
                    border.width: (Config.values.lockBlinkColor ?? "#cba6f7") === modelData ? 3 : 0
                    border.color: Theme.ink
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Config.set("lockBlinkColor", parent.modelData) }
                }
            }
        }
        Heading { text: "Lock screen program" }
        Note { text: Config.lock }
        Field { hint: "Path of a program that locks, Enter"; onEntered: text => menu.check("-x", text, () => Config.set("lockCommand", text), "There is no program that can be run at " + text + ".") }
        IconButton { visible: Config.chosen.lockCommand !== undefined; outline: true; label: "Usual lock program"; onClicked: Config.unset("lockCommand") }
        Note { text: "Programs in the dock are added and pinned from the dock itself; brightness and night light are in the Displays menu." }
        Note { text: menu.complaint; color: Theme.error }
    }

    Rectangle { width: parent.width; height: 1; color: Theme.line }
    Note { text: "Saved apart from config.json, which stays as you wrote it." }
    IconButton {
        outline: !menu.sure
        danger: menu.sure
        label: menu.sure ? "Again to reset everything chosen here" : "Reset to config.json and defaults"
        onClicked: {
            if (!menu.sure) { menu.sure = true; return; }
            menu.sure = false;
            Config.reset();
            Store.idle = ({});
            Store.calendarWeekStart = "";
            Store.calendarCombine = false;
            Store.save();
        }
    }
}
