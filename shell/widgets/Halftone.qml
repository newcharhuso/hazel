import QtQuick
import qs.core

// Phantom's halftone: red dots that grow toward the lower right, in the corner of a surface that moves too
// much to repaint as a whole (an opening menu).
Canvas {
    property real reach: 170
    width: reach; height: reach
    anchors { right: parent.right; bottom: parent.bottom; margins: 2 }
    visible: Theme.phantom
    onVisibleChanged: if (visible) requestPaint()
    onPaint: {
        const c = getContext("2d");
        c.reset();
        const red = Theme.primary;
        c.fillStyle = "rgba(" + Math.round(red.r * 255) + "," + Math.round(red.g * 255) + "," + Math.round(red.b * 255) + ",0.5)";
        const step = 7;
        for (let y = 0; y < reach; y += step)
            for (let x = ((y / step) % 2) * step / 2; x < reach; x += step) {
                const r = (x + y - reach) / reach * 2.6;
                if (r > 0.3) { c.beginPath(); c.arc(x, y, Math.min(r, 3.2), 0, 2 * Math.PI); c.fill(); }
            }
    }
}
