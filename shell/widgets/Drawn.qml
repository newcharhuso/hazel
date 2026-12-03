import QtQuick
import QtQuick.Shapes
import qs.core

// An icon the font lacks, drawn the same way: a path on a 24 point grid with a 2 point round line.
Item {
    id: root
    property string path: ""
    property int size: 19
    property color color: Theme.ink
    width: size
    height: size
    Shape {
        width: 24; height: 24
        scale: root.size / 24
        transformOrigin: Item.TopLeft
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.color; strokeWidth: 2; fillColor: "transparent"
            capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.path }
        }
    }
}
