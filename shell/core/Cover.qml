pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

// Fetches the cover of what is playing for the lock screen, where the player only names a web address.
Singleton {
    id: root

    // The players the sidebar offers: with "mediaIgnoreBrowsers" on, not those of a web browser.
    readonly property bool ignoreBrowsers: Config.values.mediaIgnoreBrowsers === true
    function browser(p) {
        return /firefox|chrom|brave|vivaldi|opera|zen|librewolf|floorp|waterfox|thorium|edge|epiphany|falkon|qutebrowser|tor.?browser|mullvad.?browser/i
            .test((p.dbusName ?? "") + " " + (p.desktopEntry ?? "") + " " + (p.identity ?? ""));
    }
    readonly property var players: Mpris.players.values.filter(p => p.trackTitle && !(ignoreBrowsers && browser(p)))
    readonly property var player: players.find(p => p.isPlaying) ?? players[0] ?? null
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
