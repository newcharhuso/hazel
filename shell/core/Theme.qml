pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var colors: ({})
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
    readonly property real solid: Math.max(0.2, Math.min(Config.values.opacity ?? 0.55, 1))
    function veil(more) { return alpha(surface, Math.min(solid + more, 1)); }
    readonly property color card: veil(0)
    readonly property color panel: veil(0.05)
    readonly property color line: alpha(ink, 0.14)
    readonly property color soft: alpha(ink, 0.11)
    readonly property color faded: alpha(ink, 0.78)

    readonly property string standardFont: "JetBrainsMono Nerd Font"
    readonly property var families: Qt.fontFamilies()
    readonly property string font: families.includes(Config.values.font) ? Config.values.font : standardFont
    readonly property int radius: Math.max(4, Math.min(Number(Config.values.radius) || 18, 28))
    readonly property string icons: iconFont.name
    FontLoader { id: iconFont; source: "file://" + Quickshell.shellDir + "/fonts/tabler.ttf" }

    FileView {
        path: Quickshell.shellDir + "/../palette/Hazel.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try { root.colors = JSON.parse(text()).dark; }
            catch (e) { console.warn("Palette:", e); }
        }
    }
}
