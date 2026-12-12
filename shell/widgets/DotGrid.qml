import QtQuick
import qs.core

// The "dotGrid" option: a faint notebook grid of dots over a rounded surface, clear of its corners.
Canvas {
    id: root
    property real rounding: Theme.radius
    anchors.fill: parent
    visible: Config.values.dotGrid === true
    readonly property color dot: Theme.alpha(Theme.ink, 0.1)
    onDotChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onVisibleChanged: if (visible) requestPaint()
    onPaint: {
        const c = getContext("2d"), step = 10, r = rounding, inset = 8;
        c.clearRect(0, 0, width, height);
        c.fillStyle = dot;
        for (let x = inset; x < width - inset + 1; x += step)
            for (let y = inset; y < height - inset + 1; y += step) {
                const dx = Math.max(r - x, x - (width - r), 0), dy = Math.max(r - y, y - (height - r), 0);
                if (dx * dx + dy * dy > (r - 6) * (r - 6)) continue;
                c.beginPath(); c.arc(x, y, 0.9, 0, 6.2832); c.fill();
            }
    }
}
