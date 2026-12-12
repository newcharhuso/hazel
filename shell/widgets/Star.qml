import QtQuick
import qs.core

// A five-pointed star: Phantom's bullet and mark for today.
Canvas {
    id: root
    property color color: Theme.primary
    width: 14; height: 14
    onColorChanged: requestPaint()
    onWidthChanged: requestPaint()
    onPaint: {
        const c = getContext("2d");
        c.reset();
        c.beginPath();
        for (let i = 0; i < 10; i++) {
            const r = (i % 2 ? 0.21 : 0.5) * width, a = -Math.PI / 2 + i * Math.PI / 5;
            c.lineTo(width / 2 + r * Math.cos(a), height / 2 + r * Math.sin(a));
        }
        c.closePath();
        c.fillStyle = "rgb(" + Math.round(color.r * 255) + "," + Math.round(color.g * 255) + "," + Math.round(color.b * 255) + ")";
        c.fill();
    }
}
