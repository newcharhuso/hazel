pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Tells the phone, through KDE Connect, about downloads that finished: the engine's, Steam's and Heroic's. What
// could not be told is kept, over restarts too, and told when the phone answers again.
Singleton {
    id: root

    readonly property bool enabled: Config.values.phoneDownloads !== false
    readonly property var finished: Downloads.finished

    function key(item) { return item.gid + "@" + item.time; }
    // Takes note of what has newly finished. `phoneSince` keeps the history from before out of it.
    function note() {
        if (!Store.ready) return;
        const now = Math.floor(Date.now() / 1000);
        if (!enabled || Store.phoneSince === 0) {
            if (Store.phoneSince === now && Store.phoneQueue.length === 0) return;
            Store.phoneSince = now; Store.phoneQueue = []; Store.save();
            return;
        }
        const fresh = finished.filter(i => (i.time ?? 0) >= Store.phoneSince && !Store.phoneTold.includes(key(i)));
        if (fresh.length === 0) return;
        Store.phoneTold = Store.phoneTold.concat(fresh.map(key)).slice(-200);
        Store.phoneQueue = Store.phoneQueue.concat(fresh.map(i => i.name || "A file")).slice(-50);
        Store.save();
        send();
    }
    function send() {
        const waiting = Store.phoneQueue;
        if (!enabled || sender.running || waiting.length === 0) return;
        // All that waited in one message: a phone shows one of these at a time.
        const names = waiting.slice(0, 3).join(", ") + (waiting.length > 3 ? " and " + (waiting.length - 3) + " more" : "");
        sender.count = waiting.length;
        sender.command = ["/usr/bin/python3", "-I", Quickshell.shellDir + "/phone.py", "tell",
            (waiting.length === 1 ? "Download finished: " : waiting.length + " downloads finished: ") + names];
        sender.running = true;
    }

    onFinishedChanged: note()
    onEnabledChanged: note()
    Component.onCompleted: note()
    Connections { target: Store; function onReadyChanged() { root.note(); root.send(); } }
    Process {
        id: sender
        property int count: 0
        onExited: code => {
            if (code !== 0) return; // nobody to tell yet
            Store.phoneQueue = Store.phoneQueue.slice(count);
            Store.save();
            root.send();
        }
    }
    Timer { interval: 30000; repeat: true; running: root.enabled && Store.phoneQueue.length > 0; onTriggered: root.send() }
}
