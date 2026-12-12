import QtQuick
import Quickshell
import Quickshell.Io

// The lock screen's colours. They follow the shell's theme ("theme" in its config or settings, as in Settings →
// Look): Hazel's own warm colours, or the palette of another theme (palette/<name>.json). Without the palette
// file it stays Hazel.
Scope {
    id: root

    readonly property string home: Quickshell.env("HOME")
    FileView { id: config; path: root.home + "/.config/hazel/config.json"; blockLoading: true; printErrors: false; watchChanges: true; onFileChanged: reload() }
    FileView { id: settings; path: root.home + "/.local/state/hazel/settings.json"; blockLoading: true; printErrors: false; watchChanges: true; onFileChanged: reload() }
    function read(view) { try { return JSON.parse(view.text()); } catch (e) { return {}; } }
    // The settings made in the shell win over the config file, as there.
    readonly property string name: {
        const asked = read(settings).theme ?? read(config).theme ?? "Hazel";
        return /^[A-Za-z0-9_-]+$/.test(asked) ? asked : "Hazel";
    }
    FileView {
        id: palette
        path: root.name === "Hazel" ? "" : root.home + "/.local/share/hazel/palette/" + root.name + ".json"
        blockLoading: true; printErrors: false; watchChanges: true; onFileChanged: reload()
    }
    readonly property var chosen: { try { return path_ok ? JSON.parse(palette.text()) : null; } catch (e) { return null; } }
    readonly property bool path_ok: root.name !== "Hazel"
    // Another theme in use: its palette's colours, and its style (dots, corner size).
    readonly property bool other: chosen !== null && chosen.dark !== undefined
    readonly property var p: other ? chosen.dark : ({})
    readonly property bool dotted: other && chosen.style?.dots === true
    readonly property int radius: dotted ? 24 : 18
    function pick(key, fallback) { return other && p[key] ? p[key] : fallback; }

    readonly property color background: pick("mSurface", "#1a1409")
    readonly property color ink: pick("mOnSurface", "#fff7e9")
    readonly property color faded: Qt.alpha(ink, dotted ? 0.64 : 0.65)
    // The password cells and cards: the sidebar's glass when the theme is dotted.
    readonly property color surface: dotted ? Qt.rgba(0.13, 0.13, 0.13, chosen.style?.opacity ?? 0.49) : Qt.rgba(28 / 255, 26 / 255, 12 / 255, 0.74)
    readonly property color line: dotted ? Qt.alpha(ink, 0.06) : Qt.rgba(1, 247 / 255, 233 / 255, 0.14)
    readonly property color tint: Qt.alpha(ink, 0.08) // a quiet fill on a card
    readonly property color hover: Qt.alpha(ink, 0.12)
    readonly property color primary: pick("mPrimary", "#efe4cc")
    readonly property color primaryInk: pick("mOnPrimary", "#2c271b")
    readonly property color orange: pick("mSecondary", "#ff9f67")
    readonly property color orangeDot: pick("mOnSecondary", "#2c1a0c")
    property color blink: "#cba6f7" // a power button chosen, and the cells asking for its password
    readonly property color error: pick("mError", "#f3798c")
    readonly property color success: pick("mTertiary", "#cef058")
    readonly property color text: "white"

    FontLoader { id: dotFont; source: root.dotted ? "file://" + root.home + "/.local/share/hazel/shell/fonts/Doto.ttf" : "" }
    readonly property bool dotsReady: dotted && dotFont.status === FontLoader.Ready
    readonly property string displayFont: dotsReady ? dotFont.name : "JetBrainsMono NF SemiBold"
    readonly property string uiFont: "JetBrainsMono NF SemiBold"
}
