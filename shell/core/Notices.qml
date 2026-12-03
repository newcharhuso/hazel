pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Notifications

// The desktop's notification service, with popups and a history. The history lives in the runtime
// directory: private to the user, in memory, gone at reboot.
Singleton {
    id: root

    property var history: []
    property double seen: 0
    readonly property int unread: history.filter(n => n.ms > seen).length
    property var popups: [] // live notifications currently on screen
    readonly property double run: Date.now() // keeps ids of different runs apart

    function markSeen() {
        seen = Date.now();
        seenFile.setText(String(seen));
    }
    function clear() {
        history = [];
        historyFile.setText("[]");
        if (server.item) for (const n of [...server.item.trackedNotifications.values]) n.dismiss();
    }
    function hide(note) { popups = popups.filter(n => n !== note); }
    function record(note) {
        if (note.transient) return;
        const key = run + ":" + note.id;
        const old = history.find(n => n.key === key);
        const entry = { key: key, app: note.appName, summary: note.summary, body: note.body.slice(0, 600), ms: old ? old.ms : Date.now() };
        history = [entry].concat(history.filter(n => n.key !== key)).slice(0, 50);
        historyFile.setText(JSON.stringify(history));
    }

    LazyLoader {
        id: server
        active: Config.standalone
        NotificationServer {
            keepOnReload: false
            persistenceSupported: true
            bodySupported: true
            bodyMarkupSupported: false
            actionsSupported: true
            imageSupported: true
            onNotification: note => {
                note.tracked = true;
                root.record(note);
                if (!Store.dnd || note.urgency === NotificationUrgency.Critical)
                    root.popups = [note].concat(root.popups).slice(0, 4);
            }
        }
    }
    // A replaced notification changes in place; keep the history in step and forget closed ones.
    Instantiator {
        model: server.item ? server.item.trackedNotifications : null
        delegate: Connections {
            required property var modelData
            target: modelData
            function onSummaryChanged() { Qt.callLater(root.record, modelData); }
            function onBodyChanged() { Qt.callLater(root.record, modelData); }
            function onClosed() { root.hide(modelData); }
        }
    }

    FileView {
        id: historyFile
        path: Config.runtime + "/hazel-notifications.json"
        printErrors: false
        watchChanges: !Config.standalone
        onFileChanged: reload()
        onLoaded: {
            try { root.history = JSON.parse(text()); } catch (e) {}
        }
    }
    FileView {
        id: seenFile
        path: Config.runtime + "/hazel-notifications-seen"
        printErrors: false
        onLoaded: root.seen = Number(text()) || 0
    }
}
