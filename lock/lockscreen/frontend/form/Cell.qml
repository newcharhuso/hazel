import QtQuick
import QtQuick.VectorImage

Item {
    id: root

    required property var theme
    required property var visual

    width: 80
    height: 80
    opacity: visual.mode === "hidden" ? 0 : 1

    function isShapeMode() {
        return visual.mode === "shape" || visual.mode === "delete";
    }

    // Each theme has four shapes of its own (assets/shapes/); Hazel's also stand in where a palette is missing.
    function shapeSource(shape) {
        const i = Math.max(0, Math.min(3, shape));
        if (theme.ownShapes) return "file://" + encodeURI(theme.ownShapes) + "/" + i + ".svg";
        const set = theme.other && ["Nothing", "NieR", "Phantom"].includes(theme.name) ? theme.name : "Hazel";
        return Qt.resolvedUrl("../assets/shapes/" + set + "/" + i + ".svg");
    }

    Tile {
        radius: root.theme.cellRadius
        readonly property string mode: root.visual.mode
        color: {
            if (mode === "caretOn" || mode === "caretEnter")
                return root.theme.orange;
            if (mode === "shape")
                return root.theme.shapeFill;
            if (mode === "delete" || mode === "errorFill")
                return root.theme.error;
            if (mode === "successFill")
                return root.theme.success;
            return root.theme.surface;
        }
        border.width: mode === "errorOutline" || mode === "successOutline" ? 2 : color === root.theme.surface ? 1 : 0
        border.color: mode === "errorOutline" ? root.theme.error : mode === "successOutline" ? root.theme.success : root.theme.line
    }

    // Preloads in the background; a load still running when shown finishes at once.
    Loader {
        anchors.centerIn: parent
        asynchronous: !visible
        visible: root.isShapeMode()
        sourceComponent: VectorImage {
            width: 80
            height: 80
            source: root.shapeSource(root.visual.shape)
            fillMode: VectorImage.PreserveAspectFit
            preferredRendererType: VectorImage.CurveRenderer
        }
    }

    Loader {
        anchors.centerIn: parent
        asynchronous: !visible
        visible: root.visual.mode === "caretEnter"
        sourceComponent: VectorImage {
            objectName: "enterBlinker"
            width: 27
            height: 27
            source: Qt.resolvedUrl("../assets/blinker-enter-glyph.svg")
            preferredRendererType: VectorImage.CurveRenderer
        }
    }

    Rectangle {
        width: 10
        height: 10
        radius: root.theme.own ? 0 : 5
        rotation: root.theme.phantom ? 45 : 0 // a diamond
        anchors.centerIn: parent
        color: root.visual.mode === "caretOn" ? root.theme.orangeDot : root.theme.primary
        visible: root.visual.mode === "idleDot" || root.visual.mode === "caretOn" || root.visual.mode === "caretOff"
    }

    Behavior on opacity { NumberAnimation { duration: 45 } }
}
