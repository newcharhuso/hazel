import QtQuick
import qs.core

// Phantom's surface: a slab whose corners lean in a little, each its own way, edged in white, with a hard red
// shadow and a corner of halftone dots. It lies behind what fills its parent, and its shadow falls outside it.
Canvas {
    id: root

    property real lean: 5          // how far a corner may stand in from the parent's
    property real drop: 6          // the shadow's offset
    property bool dots: true
    property color fill: Theme.card
    property color edge: Theme.ink
    property color shadow: Theme.primary
    readonly property real seed: Math.random() // each slab leans its own way, kept while it lives

    width: parent ? parent.width + drop : 0
    height: parent ? parent.height + drop : 0
    z: -1
    visible: Theme.phantom
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onFillChanged: requestPaint()
    onEdgeChanged: requestPaint()
    onShadowChanged: requestPaint()
    onVisibleChanged: if (visible) requestPaint()

    function css(c) { return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + c.a + ")"; }
    function n(i) { const v = Math.sin(seed * 1000 + i * 12.9898) * 43758.5453; return v - Math.floor(v); }

    onPaint: {
        const c = getContext("2d");
        c.reset();
        if (!visible || width < 2 * drop || height < 2 * drop) return;
        const w = width - drop, h = height - drop, l = lean, d = lean * 0.6;
        const p = [[n(0) * l, n(1) * d], [w - n(2) * l, n(3) * d], [w - n(4) * l, h - n(5) * d], [n(6) * l, h - n(7) * d]];
        const shape = (dx, dy) => {
            c.beginPath();
            c.moveTo(p[0][0] + dx, p[0][1] + dy);
            for (let i = 1; i < 4; i++) c.lineTo(p[i][0] + dx, p[i][1] + dy);
            c.closePath();
        };
        shape(drop, drop); c.fillStyle = css(shadow); c.fill();
        shape(0, 0); c.fillStyle = css(fill); c.fill();
        if (dots) {
            // Dots that grow toward the lower right corner, as printed comics shade.
            c.save(); shape(0, 0); c.clip();
            c.fillStyle = css(Qt.rgba(shadow.r, shadow.g, shadow.b, 0.5));
            const step = 7, reach = Math.min(170, w * 0.6, h * 0.9);
            for (let y = h - reach; y < h; y += step)
                for (let x = w - reach + ((y / step) % 2) * step / 2; x < w; x += step) {
                    const r = ((x - (w - reach)) + (y - (h - reach)) - reach) / reach * 2.6;
                    if (r > 0.3) { c.beginPath(); c.arc(x, y, Math.min(r, 3.2), 0, 2 * Math.PI); c.fill(); }
                }
            c.restore();
        }
        shape(0, 0); c.lineWidth = 2; c.strokeStyle = css(edge); c.stroke();
    }
}
