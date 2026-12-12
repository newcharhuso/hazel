import QtQuick
import qs.core
import "../DotIcons.js" as Dots

// A weather picture made of dots, the width of `size` (see DotIcons.js).
Item {
    id: root
    property int code: 0
    property bool day: true
    property real size: 30
    property color color: Theme.ink
    readonly property var rows: Dots.forCode(code, day)
    readonly property int across: rows.reduce((m, r) => Math.max(m, r.length), 1)
    readonly property real step: size / Math.max(across, rows.length)
    width: size
    height: rows.length * step
    Repeater {
        model: root.rows.length * root.across
        Rectangle {
            required property int index
            readonly property int row: Math.floor(index / root.across)
            readonly property int col: index % root.across
            visible: (root.rows[row] ?? "").charAt(col) === "X"
            x: col * root.step + root.step * 0.09; y: row * root.step + root.step * 0.09
            width: root.step * 0.82; height: width; radius: Theme.round(width / 2)
            color: root.color
        }
    }
}
