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
    readonly property color primary: role("mPrimary", "#efe4cc")
    readonly property color primaryInk: role("mOnPrimary", "#2c271b")
    readonly property color error: role("mError", "#f3798c")
    readonly property color secondary: role("mSecondary", "#ff9f67")
    readonly property color tertiary: role("mTertiary", "#cef058")

    readonly property color card: alpha(surface, 0.76)
    readonly property color panel: alpha(surface, 0.82)
    readonly property color line: alpha(ink, 0.14)
    readonly property color soft: alpha(ink, 0.11)
    readonly property color faded: alpha(ink, 0.78)

    readonly property string font: "JetBrainsMono Nerd Font"
    readonly property int radius: 18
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
