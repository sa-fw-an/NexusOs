import QtQuick
import qs.modules.common
import qs.modules.common.widgets.shapes
import "shapes/geometry/offset.js" as Offset
import "shapes/shapes/corner-rounding.js" as CornerRounding
import "shapes/shapes/rounded-polygon.js" as RoundedPolygon
import "shapes/material-shapes.js" as MaterialShapes

Item {
    id: root
    property int sides: 12  
    property int implicitSize: 100
    property alias color: shapeCanvas.color

    implicitWidth: implicitSize
    implicitHeight: implicitSize

    // Working out a new shape and the way to it takes tens of ms: not at every step of a slider, only when it rests
    property int shownSides: sides // bound until this is made
    Component.onCompleted: shownSides = sides
    onSidesChanged: sidesRest.restart()
    Timer { id: sidesRest; interval: 120; onTriggered: root.shownSides = root.sides }

    property var cornerRounding: new CornerRounding.CornerRounding((shownSides < 17 ? 1.5 : 1.1) / Math.max(shownSides, 1))

    ShapeCanvas {
        id: shapeCanvas
        anchors.fill: parent
        // NexusOS style shape family (Appearance.style.shape): cookie = as today; else one silhouette
        readonly property string family: Appearance.style.shape
        roundedPolygon: family === "pixel" ? MaterialShapes.getPixelCircle()
            : family === "pill" ? MaterialShapes.getCircle()
            : family === "squircle" ? MaterialShapes.getSquare()
            : family === "sharp" ? RoundedPolygon.RoundedPolygon.rectangle(1, 1).normalized()
            : cookiePolygon
        readonly property var cookiePolygon: switch(root.shownSides) {
            case 0: return MaterialShapes.getCircle();
            case 1: return MaterialShapes.getCircle();
            case 4: return MaterialShapes.getCookie4Sided();
            case 6: return MaterialShapes.getCookie6Sided();
            case 7: return MaterialShapes.getCookie7Sided();
            case 9: return MaterialShapes.getCookie9Sided();
            case 12: return MaterialShapes.getCookie12Sided();
            default: return RoundedPolygon.RoundedPolygon.star(root.shownSides, 1, 0.8, root.cornerRounding)
                .transformed((x, y) => MaterialShapes.rotate30.map(new Offset.Offset(x, y)))
                .normalized();
        }
    }
}

