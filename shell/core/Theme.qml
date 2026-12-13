pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property var file: ({}) // palette/<theme>.json
    readonly property var style: file.style ?? ({}) // the palette's own defaults for "radius" and "opacity"; the config still wins
    readonly property var colors: file[mode] ?? file.dark ?? ({})

    // "theme": the name of a file in palette/.
    readonly property var themes: ["Hazel", "Nothing", "NieR", "Phantom"]
    readonly property string theme: themes.includes(Config.values.theme) ? Config.values.theme : "Hazel"
    // Light and dark, where the palette says it has both ("modes"): "themeMode" in the config or settings.
    readonly property bool modes: style.modes === true && file.light !== undefined
    readonly property string mode: !modes ? "dark" : ["light", "dark"].includes(Config.values.themeMode) ? Config.values.themeMode : style.mode ?? "dark"
    // NieR:Automata's menus: paper and ink, square corners, a fine grid. The look keeps its own highlight, corners
    // and solidity, so those settings, made for the other themes, do not reach it.
    readonly property bool nier: style.nier === true
    // Phantom: a heist-comic look of red, black and white, crooked slabs with hard shadows, cut-out lettering and
    // stars. It too keeps its own highlight, corners and solidity.
    readonly property bool phantom: style.phantom === true
    readonly property bool own: nier || phantom
    // Rows, tiles and buttons that turn over when pointed at or chosen: what fills them then, and the words on it.
    readonly property bool turns: nier || phantom
    readonly property color turnFill: phantom ? primary : ink
    readonly property color turnInk: phantom ? primaryInk : surface
    function round(r) { return own ? 0 : r; }
    // When a menu last opened (MenuHost sets it): Phantom's rows made just after it slide in one by one.
    property double openedAt: 0
    function role(name, fallback) { return colors[name] ?? fallback; }
    function alpha(color, a) { return Qt.rgba(color.r, color.g, color.b, a); }

    readonly property color surface: role("mSurface", "#1c1a0c")
    readonly property color ink: role("mOnSurface", "#fff7e9")
    // "accent": "#rrggbb" replaces the palette's highlight colour; the text on it turns dark or light to suit.
    readonly property string accent: !own && /^#[0-9a-fA-F]{6}$/.test(Config.values.accent ?? "") ? Config.values.accent : ""
    readonly property color primary: accent ? accent : role("mPrimary", "#efe4cc")
    readonly property color primaryInk: !accent ? role("mOnPrimary", "#2c271b")
        : primary.r * 0.299 + primary.g * 0.587 + primary.b * 0.114 > 0.55 ? "#1c1a14" : "#ffffff"
    readonly property color error: role("mError", "#f3798c")
    readonly property color secondary: role("mSecondary", "#ff9f67")
    readonly property color tertiary: role("mTertiary", "#cef058")
    readonly property color blue: role("mBlue", "#89b4fa") // most palettes have none

    // How solid the surfaces are, 1 being not see-through at all: "opacity" in the config. The compositor's
    // blur shows through the rest.
    readonly property real solid: Math.max(0.2, Math.min((own ? undefined : Config.values.opacity) ?? style.opacity ?? 0.55, 1))
    function veil(more) { return alpha(surface, Math.min(solid + more, 1)); }
    readonly property color card: veil(0)
    // A cell set into a card or menu: a darker patch; in the dotted look one more thin layer of black glass.
    // Measured from Nothing OS 5.0: one more layer of its glass (#212121 at 49 %), and a little denser for a hover.
    readonly property color glass: Qt.rgba(0.13, 0.13, 0.13, 0.49)
    readonly property color glassMore: Qt.rgba(0.13, 0.13, 0.13, 0.7)
    readonly property color cell: nier ? alpha(ink, 0.08) : phantom ? alpha(ink, 0.07) : dotted ? glass : alpha(surface, 0.75)
    readonly property color cellEdge: nier ? alpha(ink, 0.3) : "transparent"
    readonly property color panel: veil(0.05)
    readonly property color line: alpha(ink, nier ? 0.45 : phantom ? 0.3 : dotted ? 0.06 : 0.14)
    readonly property color soft: alpha(ink, nier ? 0.14 : phantom ? 0.16 : 0.11)
    readonly property color faded: alpha(ink, nier ? 0.82 : dotted ? 0.64 : 0.78)

    readonly property string standardFont: "JetBrainsMono Nerd Font"
    readonly property var families: Qt.fontFamilies()
    readonly property string font: families.includes(Config.values.font) ? Config.values.font
        : nier && nierFont.status === FontLoader.Ready ? nierFont.name
        : phantom && phantomFont.status === FontLoader.Ready ? phantomFont.name : standardFont
    readonly property int radius: own ? 0 : Math.max(4, Math.min(Number(Config.values.radius) || Number(style.radius) || 18, 28))
    FontLoader { id: nierFont; source: "file://" + Quickshell.shellDir + "/fonts/NierSans.ttf" }
    FontLoader { id: phantomFont; source: phantom ? "file://" + Quickshell.shellDir + "/fonts/PhantomSans.ttf" : "" }
    FontLoader { id: phantomDisplay; source: phantom ? "file://" + Quickshell.shellDir + "/fonts/PhantomDisplay.ttf" : "" }
    FontLoader { id: phantomSerif; source: phantom ? "file://" + Quickshell.shellDir + "/fonts/PhantomSerif.ttf" : "" }
    // The cut-out letters of Phantom's headings take turns between these two (see Ransom).
    readonly property string serif: phantomSerif.status === FontLoader.Ready ? phantomSerif.name : "serif"
    // Nothing's look: a palette's style may say "dots": a dot-matrix face for the big numbers, bars made of dots.
    readonly property bool dotted: style.dots === true
    readonly property string display: dotted && dotFont.status === FontLoader.Ready ? dotFont.name
        : phantom && phantomDisplay.status === FontLoader.Ready && !families.includes(Config.values.font) ? phantomDisplay.name : font
    readonly property string icons: iconFont.name
    FontLoader { id: dotFont; source: "file://" + Quickshell.shellDir + "/fonts/Doto.ttf" }
    // "solidIcons": Material (Rounded) icons in place of Tabler's lines; unset, the Nothing look has them and Hazel's does not.
    readonly property bool solidIcons: typeof Config.values.solidIcons === "boolean" ? Config.values.solidIcons : dotted || own
    readonly property string materialIcons: materialFont.status === FontLoader.Ready ? materialFont.name : ""
    FontLoader { id: materialFont; source: "file://" + Quickshell.shellDir + "/fonts/MaterialIconsRound-Regular.otf" }
    FontLoader { id: iconFont; source: "file://" + Quickshell.shellDir + "/fonts/tabler.ttf" }

    // "terminalTheme": kitty's and tmux's colours follow the theme. The shell writes ~/.local/state/hazel/kitty.conf
    // and tmux.conf for it, asks the running kitties to reload their config, and has a running tmux source its file
    // and run tpm again, whose plugins fill in the status line. kitty.conf and tmux.conf include those files (see
    // docs/details.md).
    readonly property bool terminalOn: Config.values.terminalTheme === true
    onTerminalOnChanged: if (terminalOn) syncTerminal()
    onThemeChanged: if (terminalOn) syncTerminal()
    onModeChanged: if (terminalOn) syncTerminal()
    // for what changed while the sidebar was not running
    Component.onCompleted: if (terminalOn) syncTerminal()
    function syncTerminal() {
        terminal.running = false;
        const state = Quickshell.env("HOME") + "/.local/state/hazel";
        // only what changed is reloaded, so a start of the sidebar leaves the terminals alone
        terminal.command = ["sh", "-c", 'new() { was=$(cksum <"$2" 2>/dev/null); python3 "$1" "$pal" "$2" "$mode" && [ "$(cksum <"$2")" != "$was" ]; }; '
            + 'pal=$2; mode=$4; new "$1/kitty.py" "$3/kitty.conf" && pkill -USR1 -x kitty; '
            + 'new "$1/nvim.py" "$3/nvim/colors/hazel.lua" && pkill -USR1 -x nvim; '
            + 'new "$1/tmux.py" "$3/tmux.conf" && tmux has-session 2>/dev/null && tmux source-file "$3/tmux.conf" && '
            + 'p=$(tmux show-environment -g TMUX_PLUGIN_MANAGER_PATH 2>/dev/null | cut -d= -f2-) && [ -x "${p}tpm/tpm" ] && tmux run-shell "${p}tpm/tpm"; true',
            "sh", Quickshell.shellDir, Quickshell.shellDir + "/../palette/" + theme + ".json", state, mode];
        terminal.running = true;
    }
    Process { id: terminal }

    FileView {
        path: Quickshell.shellDir + "/../palette/" + root.theme + ".json"
        watchChanges: true
        onFileChanged: reload()
        blockLoading: true // as the settings, see Config
        onPathChanged: waitForJob()
        Component.onCompleted: waitForJob()
        onLoaded: {
            try { root.file = JSON.parse(text()); }
            catch (e) { console.warn("Palette:", e); }
        }
    }
}
