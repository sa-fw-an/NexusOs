import QtQuick
import QtQuick.Shapes
import qs.modules.common
import "shapes/material-shapes.js" as MaterialShapes
import "shapes/shapes/rounded-polygon.js" as RoundedPolygon

/**
 * The 12-sided cookie of MaterialCookie.qml for things that come and go (notification cards). MaterialCookie draws on a Canvas,
 * which has no picture yet in the first frames of its life; a Shape is there from the first one. It does not change its form.
 */
Shape {
    id: root
    property real implicitSize: 44
    property color color
    implicitWidth: implicitSize
    implicitHeight: implicitSize
    preferredRendererType: Shape.CurveRenderer
    readonly property string family: Appearance.style.shape
    readonly property var polygon: family === "pixel" ? MaterialShapes.getPixelCircle()
        : family === "pill" ? MaterialShapes.getCircle()
        : family === "squircle" ? MaterialShapes.getSquare()
        : family === "sharp" ? RoundedPolygon.RoundedPolygon.rectangle(1, 1).normalized()
        : MaterialShapes.getCookie12Sided()
    ShapePath {
        strokeWidth: -1
        fillColor: root.color
        PathSvg {
            path: {
                const n = v => (v * root.implicitSize).toFixed(3), c = root.polygon.cubics;
                return `M${n(c[0].anchor0X)} ${n(c[0].anchor0Y)}` + c.map(q => `C${n(q.control0X)} ${n(q.control0Y)} ${n(q.control1X)} ${n(q.control1Y)} ${n(q.anchor1X)} ${n(q.anchor1Y)}`).join("") + "Z";
            }
        }
    }
}
