pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var colors: ({})
    property var style: ({}) // the palette's own defaults for "radius" and "opacity"; the config still wins

    // "theme": the name of a file in palette/ (Hazel, Nothing).
    readonly property var themes: ["Hazel", "Nothing"]
    readonly property string theme: themes.includes(Config.values.theme) ? Config.values.theme : "Hazel"
    function role(name, fallback) { return colors[name] ?? fallback; }
    function alpha(color, a) { return Qt.rgba(color.r, color.g, color.b, a); }

    readonly property color surface: role("mSurface", "#1c1a0c")
    readonly property color ink: role("mOnSurface", "#fff7e9")
    // "accent": "#rrggbb" replaces the palette's highlight colour; the text on it turns dark or light to suit.
    readonly property string accent: /^#[0-9a-fA-F]{6}$/.test(Config.values.accent ?? "") ? Config.values.accent : ""
    readonly property color primary: accent ? accent : role("mPrimary", "#efe4cc")
    readonly property color primaryInk: !accent ? role("mOnPrimary", "#2c271b")
        : primary.r * 0.299 + primary.g * 0.587 + primary.b * 0.114 > 0.55 ? "#1c1a14" : "#ffffff"
    readonly property color error: role("mError", "#f3798c")
    readonly property color secondary: role("mSecondary", "#ff9f67")
    readonly property color tertiary: role("mTertiary", "#cef058")
    readonly property color blue: "#89b4fa" // the palette has none

    // How solid the surfaces are, 1 being not see-through at all: "opacity" in the config. The compositor's
    // blur shows through the rest.
    readonly property real solid: Math.max(0.2, Math.min(Config.values.opacity ?? style.opacity ?? 0.55, 1))
    function veil(more) { return alpha(surface, Math.min(solid + more, 1)); }
    readonly property color card: veil(0)
    // A cell set into a card or menu: a darker patch; in the dotted look one more thin layer of black glass.
    // Measured from Nothing OS 5.0: one more layer of its glass (#212121 at 49 %), and a little denser for a hover.
    readonly property color glass: Qt.rgba(0.13, 0.13, 0.13, 0.49)
    readonly property color glassMore: Qt.rgba(0.13, 0.13, 0.13, 0.7)
    readonly property color cell: dotted ? glass : alpha(surface, 0.75)
    readonly property color cellEdge: "transparent"
    readonly property color panel: veil(0.05)
    readonly property color line: alpha(ink, dotted ? 0.06 : 0.14)
    readonly property color soft: alpha(ink, 0.11)
    readonly property color faded: alpha(ink, dotted ? 0.64 : 0.78)

    readonly property string standardFont: "JetBrainsMono Nerd Font"
    readonly property var families: Qt.fontFamilies()
    readonly property string font: families.includes(Config.values.font) ? Config.values.font : standardFont
    readonly property int radius: Math.max(4, Math.min(Number(Config.values.radius) || Number(style.radius) || 18, 28))
    // Nothing's look: a palette's style may say "dots": a dot-matrix face for the big numbers, bars made of dots.
    readonly property bool dotted: style.dots === true
    readonly property string display: dotted && dotFont.status === FontLoader.Ready ? dotFont.name : font
    readonly property string icons: iconFont.name
    FontLoader { id: dotFont; source: "file://" + Quickshell.shellDir + "/fonts/Doto.ttf" }
    // "solidIcons": Material (Rounded) icons in place of Tabler's lines; unset, the Nothing look has them and Hazel's does not.
    readonly property bool solidIcons: typeof Config.values.solidIcons === "boolean" ? Config.values.solidIcons : dotted
    readonly property string materialIcons: materialFont.status === FontLoader.Ready ? materialFont.name : ""
    FontLoader { id: materialFont; source: "file://" + Quickshell.shellDir + "/fonts/MaterialIconsRound-Regular.otf" }
    FontLoader { id: iconFont; source: "file://" + Quickshell.shellDir + "/fonts/tabler.ttf" }

    FileView {
        path: Quickshell.shellDir + "/../palette/" + root.theme + ".json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try { const file = JSON.parse(text()); root.colors = file.dark; root.style = file.style ?? ({}); }
            catch (e) { console.warn("Palette:", e); }
        }
    }
}
