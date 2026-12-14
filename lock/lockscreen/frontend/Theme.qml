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
    // The user's own cell shapes for the theme in use: 0.svg to 3.svg in ~/.config/hazel/shapes/<theme>/.
    readonly property string ownShapesDir: root.home + "/.config/hazel/shapes/" + name
    FileView { id: shape0; path: root.ownShapesDir + "/0.svg"; blockLoading: true; printErrors: false }
    FileView { id: shape1; path: root.ownShapesDir + "/1.svg"; blockLoading: true; printErrors: false }
    FileView { id: shape2; path: root.ownShapesDir + "/2.svg"; blockLoading: true; printErrors: false }
    FileView { id: shape3; path: root.ownShapesDir + "/3.svg"; blockLoading: true; printErrors: false }
    // All four or none, so that a half-filled folder does not leave empty cells.
    readonly property string ownShapes: [shape0, shape1, shape2, shape3].every(f => f.text() !== "") ? ownShapesDir : ""
    // Another theme in use: its palette's colours, and its style (dots, corner size).
    readonly property bool other: chosen !== null && chosen.dark !== undefined
    // Light or dark, where the palette has both: "themeMode", as in the shell.
    readonly property string mode: {
        if (!other || chosen.style?.modes !== true || !chosen.light) return "dark";
        const asked = read(settings).themeMode ?? read(config).themeMode;
        return asked === "light" || asked === "dark" ? asked : chosen.style.mode ?? "dark";
    }
    readonly property var p: other ? chosen[mode] : ({})
    // Where the shell keeps this theme's own wallpaper: per mode where it has both, as in shell/core/Store.
    readonly property string wallKey: other && chosen.style?.modes === true && chosen.light ? name + " " + mode : name
    readonly property bool dotted: other && chosen.style?.dots === true
    readonly property bool nier: other && chosen.style?.nier === true // square paper with a grid, as the sidebar
    // Phantom: red, black and white, square with a white edge and a hard red shadow, as the sidebar.
    readonly property bool phantom: other && chosen.style?.phantom === true
    readonly property bool own: nier || phantom // keeps its own corners and surfaces
    readonly property int radius: own ? 0 : dotted ? 24 : 18
    readonly property int cellRadius: own ? 0 : 18
    function pick(key, fallback) { return other && p[key] ? p[key] : fallback; }

    readonly property color background: pick("mSurface", "#1a1409")
    readonly property color ink: pick("mOnSurface", "#fff7e9")
    readonly property color faded: Qt.alpha(ink, nier ? 0.82 : phantom ? 0.75 : dotted ? 0.64 : 0.65)
    // The password cells and cards: the sidebar's glass when the theme is dotted.
    readonly property color surface: own ? Qt.alpha(background, chosen.style.opacity ?? 0.95) : dotted ? Qt.rgba(0.13, 0.13, 0.13, chosen.style?.opacity ?? 0.49) : Qt.rgba(28 / 255, 26 / 255, 12 / 255, 0.74)
    readonly property color line: nier ? Qt.alpha(ink, 0.45) : phantom ? Qt.alpha(ink, 0.9) : dotted ? Qt.alpha(ink, 0.06) : Qt.rgba(1, 247 / 255, 233 / 255, 0.14)
    readonly property color tint: Qt.alpha(ink, 0.08) // a quiet fill on a card
    readonly property color hover: Qt.alpha(ink, 0.12)
    readonly property color primary: pick("mPrimary", "#efe4cc")
    readonly property color primaryInk: pick("mOnPrimary", "#2c271b")
    readonly property color orange: phantom ? primary : pick("mSecondary", "#ff9f67") // the cell being typed in
    readonly property color orangeDot: phantom ? primaryInk : pick("mOnSecondary", "#2c1a0c")
    property color blink: "#cba6f7" // a power button chosen, and the cells asking for its password
    // The tiles under the typed shapes, whose pictures are dark: in NieR's light mode the highlight is dark too.
    readonly property color shapeFill: nier && mode === "light" ? pick("mHover", "#bab5a1") : primary
    // For words drawn straight on the darkened wallpaper.
    readonly property color onWall: nier ? chosen.light.mSurface : phantom ? ink : primary
    readonly property color error: pick("mError", "#f3798c")
    readonly property color success: pick("mTertiary", "#cef058")
    readonly property color text: "white"

    FontLoader { id: dotFont; source: root.dotted ? "file://" + root.home + "/.local/share/hazel/shell/fonts/Doto.ttf" : "" }
    readonly property bool dotsReady: dotted && dotFont.status === FontLoader.Ready
    FontLoader { id: nierFont; source: root.nier ? "file://" + root.home + "/.local/share/hazel/shell/fonts/NierSans.ttf" : "" }
    readonly property bool nierReady: nier && nierFont.status === FontLoader.Ready
    FontLoader { id: phantomFont; source: root.phantom ? "file://" + root.home + "/.local/share/hazel/shell/fonts/PhantomSans.ttf" : "" }
    FontLoader { id: phantomDisplay; source: root.phantom ? "file://" + root.home + "/.local/share/hazel/shell/fonts/PhantomDisplay.ttf" : "" }
    readonly property bool phantomReady: phantom && phantomFont.status === FontLoader.Ready && phantomDisplay.status === FontLoader.Ready
    readonly property string iconFont: "JetBrainsMono NF SemiBold" // has the icons the cards use
    readonly property string displayFont: dotsReady ? dotFont.name : nierReady ? nierFont.name : phantomReady ? phantomDisplay.name : "JetBrainsMono NF SemiBold"
    readonly property string uiFont: nierReady ? nierFont.name : phantomReady ? phantomFont.name : "JetBrainsMono NF SemiBold"
}
