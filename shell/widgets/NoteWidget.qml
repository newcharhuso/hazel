import QtQuick
import Quickshell
import Quickshell.Io
import qs.core

// A sticky note on the desktop: a Markdown file, shown formatted and written as plain text. Click to write; Esc or a
// click elsewhere is done, and it saves as you type. Ctrl+wheel zooms. The cross takes the note off the desktop and keeps the file,
// unless nothing was ever written in it.
DeskFrame {
    id: card

    property string file: ""
    property real zoom: 1
    property bool writeAtOnce: false // just added
    property bool editing: false // needs the keyboard and a click elsewhere
    property string known: "" // the file's text as last read or written
    property string trouble: ""
    property bool unreadable: false // gone, or not something to write over
    signal moved(string file) // the writing had to go to another file
    signal zoomed(real zoom)
    signal pickAnother
    signal discarded

    title: file.slice(file.lastIndexOf("/") + 1).replace(/\.(md|markdown|txt)$/i, "")
    minWidth: 180
    minHeight: 120

    tools: [ IconButton { code: 0xEAAD; onClicked: { card.leave(); card.pickAnother(); } } ]

    onClosed: {
        leave();
        // Only an empty file of Hazel's own making goes with it.
        if (!unreadable && area.text === "" && known === "" && file.startsWith(Desk.notes + "/")) Quickshell.execDetached(["rm", "--", file]);
        discarded();
    }

    FileView {
        id: disk
        path: card.file
        blockAllReads: true
        blockWrites: true
        watchChanges: true
        printErrors: false
        onFileChanged: card.pull()
        onLoadFailed: card.lose("The file is not there any more.")
        onSaveFailed: card.trouble = "Not saved: the file cannot be written."
    }
    function lose(why) { unreadable = true; trouble = why; }
    // The file's text, or null if it is not to be had.
    function read() {
        unreadable = false;
        disk.reload();
        const text = disk.text();
        if (unreadable) return null;
        if (text.length > 1000000 || text.includes("�")) { lose("Not a note that can be edited here."); return null; }
        return text;
    }
    function pull() {
        const text = read();
        if (text === null) return;
        trouble = "";
        // While writing, a change from elsewhere is dealt with when saving.
        if (editing) return;
        known = text;
        if (area.text !== text) area.text = text;
    }
    function save() {
        pause.stop();
        if (!file || area.text === known) return;
        const now = read();
        if (now === null) return;
        if (now !== known && now !== area.text) {
            // Both were changed: the file keeps what it has, and this writing gets a file beside it.
            const other = file.replace(/(\.[^./]*)?$/, " (from the desktop " + Qt.formatDateTime(new Date(), "HH.mm.ss") + ")$1");
            const mine = area.text;
            aside.path = other;
            aside.setText(mine);
            if (aside.failed) { trouble = "Not saved: the file was changed elsewhere."; return; }
            known = mine;
            moved(other);
            return;
        }
        trouble = "";
        disk.setText(area.text);
        if (trouble === "") known = area.text;
    }
    FileView {
        id: aside
        property bool failed: false
        blockWrites: true
        preload: false
        printErrors: false
        onPathChanged: failed = false
        onSaveFailed: failed = true
    }

    // The Markdown to show: lines break where they were broken and _this_ is italic, as in note apps. Nothing in it
    // may fetch anything, so a picture becomes a link to it and HTML is shown as written. Links are given their colour
    // here, Qt's own being unreadable on a dark card.
    function formatted(text) {
        let fenced = false;
        const plain = part => part.replace(/!\[/g, "[").replace(/<(?=[A-Za-z\/!?])/g, "\\<")
            .replace(/(^|[^\w\\])__([^_\s](?:[^_]*[^_\s])?)__(?!\w)/g, "$1**$2**")
            .replace(/(^|[^\w\\])_([^_\s](?:[^_]*[^_\s])?)_(?!\w)/g, "$1*$2*");
        const prose = part => {
            const pieces = part.split(/!?\[([^\[\]]*)\]\(\s*([^()\s]+)(?:\s+"[^"]*")?\s*\)/);
            let out = plain(pieces[0]);
            for (let i = 1; i < pieces.length; i += 3) {
                const label = plain(pieces[i] || pieces[i + 1]), url = pieces[i + 1];
                out += (/^(https?|mailto):/i.test(url)
                    ? '<a href="' + url.replace(/"/g, "%22").replace(/</g, "%3C") + '"><font color="' + Theme.primary + '">' + label + '</font></a>'
                    : label) + plain(pieces[i + 2]);
            }
            return out;
        };
        return text.split("\n").map(line => {
            if (/^\s*(```|~~~)/.test(line)) { fenced = !fenced; return line; }
            if (fenced || /^( {4}|\t)/.test(line)) return line;
            // Code is left as it is.
            line = line.split(/(`[^`]*`)/).map((part, i) => i % 2 ? part : prose(part)).join("");
            return line.trim() ? line + "  " : line;
        }).join("\n")
            // Whatever the above took for code: no tag that could load a picture gets through.
            .replace(/\\?<(?=\s*\/?\s*(img|image|body|html|table|t[dhr]|div|style|link)\b)/gi, "‹");
    }
    function follow(link) { if (/^(https?|mailto):/i.test(link)) Quickshell.execDetached(["xdg-open", link]); }

    function write() {
        if (unreadable || editing) return;
        editing = true;
        area.forceActiveFocus();
        area.cursorPosition = area.length;
    }
    function leave() {
        if (editing) save();
        editing = false;
        area.focus = false;
    }
    onFileChanged: Qt.callLater(pull)
    Component.onCompleted: {
        pull();
        if (writeAtOnce) write();
    }
    Component.onDestruction: if (pause.running) save()
    Timer { id: pause; interval: 600; onTriggered: card.save() }

    Label {
        id: complaint
        width: parent.width
        visible: text !== ""
        height: visible ? 20 : 0
        leftPadding: 6
        text: card.trouble
        font.pixelSize: 11; color: Theme.error
    }
    Flickable {
        id: scroll
        anchors { fill: parent; topMargin: complaint.height; leftMargin: 6; rightMargin: 6 }
        contentWidth: width
        contentHeight: Math.max(height, card.editing ? area.implicitHeight : view.implicitHeight)
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        function follow(r) {
            if (contentY > r.y) contentY = r.y;
            else if (contentY + height < r.y + r.height) contentY = r.y + r.height - height;
        }
        Text {
            id: view
            width: scroll.width
            visible: !card.editing
            text: card.editing ? "" : card.formatted(area.text)
            textFormat: Text.MarkdownText
            wrapMode: Text.Wrap
            color: Theme.ink
            font: area.font
        }
        MouseArea {
            width: scroll.width; height: scroll.contentHeight
            visible: !card.editing
            hoverEnabled: true
            cursorShape: containsMouse && view.linkAt(mouseX, mouseY) ? Qt.PointingHandCursor : Qt.IBeamCursor
            onClicked: mouse => {
                const link = view.linkAt(mouse.x, mouse.y);
                if (link) card.follow(link);
                else card.write();
            }
        }
        TextEdit {
            id: area
            visible: card.editing
            width: scroll.width; height: scroll.contentHeight
            wrapMode: TextEdit.Wrap
            textFormat: TextEdit.PlainText
            readOnly: card.unreadable
            selectByMouse: true
            color: Theme.ink
            selectionColor: Theme.primary
            selectedTextColor: Theme.primaryInk
            font.family: Theme.font
            font.pixelSize: Math.round(13 * card.zoom)
            onTextChanged: if (card.editing) pause.restart()
            onCursorRectangleChanged: if (card.editing) scroll.follow(cursorRectangle)
            Keys.onEscapePressed: card.leave()
        }
        Label {
            visible: area.text === "" && !card.editing && !card.unreadable
            text: "Write a note…"
            font.pixelSize: area.font.pixelSize; color: Theme.faded
        }
    }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.NoButton
        onWheel: wheel => {
            if (wheel.modifiers & Qt.ControlModifier) {
                if (wheel.angleDelta.y) card.zoomed(Math.round(Math.max(0.7, Math.min(card.zoom * Math.pow(1.15, wheel.angleDelta.y / 120), 2.5)) * 100) / 100);
                return;
            }
            const by = wheel.pixelDelta.y || wheel.angleDelta.y / 120 * 48;
            scroll.contentY = Math.max(0, Math.min(scroll.contentY - by, scroll.contentHeight - scroll.height));
        }
    }
}
