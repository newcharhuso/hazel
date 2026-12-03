pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

// Fetches the cover of what is playing for the lock screen, where the player only names a web address.
Singleton {
    id: root

    readonly property var player: Mpris.players.values.find(p => p.isPlaying && p.trackTitle)
        ?? Mpris.players.values.find(p => p.trackTitle) ?? null
    readonly property string url: {
        const art = player?.trackArtUrl ?? "";
        return /^https?:\/\//i.test(art) ? art : "";
    }
    property string fetched: ""

    function fetch() {
        if (!Config.standalone || url === "" || url === fetched || job.running) return;
        job.url = url;
        job.exec(["/usr/bin/python3", "-I", Quickshell.shellDir + "/cover.py", url, Config.cacheDir + "/art"]);
    }
    onUrlChanged: settle.restart()
    // Skipping through tracks fetches only the one that is stayed on.
    Timer { id: settle; interval: 700; onTriggered: root.fetch() }
    Process {
        id: job
        property string url: ""
        onExited: code => {
            if (code === 0) root.fetched = url;
            else console.warn("Cover: could not be fetched");
            if (root.url !== url) settle.restart();
        }
    }
}
