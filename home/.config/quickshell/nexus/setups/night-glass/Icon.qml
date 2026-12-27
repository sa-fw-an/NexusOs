// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/nihil/style/NIcon.qml): a drawn glyph, or the usual symbol for a name that has none.
import QtQuick
import QtQuick.Shapes
import qs.modules.common.widgets
import "Glyphs.js" as Glyphs

Item {
    id: root
    property string text: ""
    property real size: 20
    property color color: Look.ink
    property real weight: 1.9
    readonly property bool drawn: text !== "" && !Glyphs.resolve(text).missing
    implicitWidth: size
    implicitHeight: size
    width: size
    height: size
    opacity: color.a
    Loader {
        active: root.drawn
        sourceComponent: Shape {
            readonly property var geometry: Glyphs.paths(root.text)
            width: 24; height: 24
            transformOrigin: Item.TopLeft
            scale: root.size / 24
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: Qt.rgba(root.color.r, root.color.g, root.color.b, 1)
                strokeWidth: Math.min(2.25, Math.max(1.15 * 24 / root.size, root.weight))
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                fillColor: "transparent"
                PathSvg { path: geometry.outline }
            }
            ShapePath {
                strokeWidth: -1
                fillColor: Qt.rgba(root.color.r, root.color.g, root.color.b, 1)
                fillRule: ShapePath.WindingFill
                PathSvg { path: geometry.filled }
            }
        }
    }
    Loader {
        anchors.centerIn: parent
        active: !root.drawn && root.text !== ""
        sourceComponent: MaterialSymbol { iconSize: root.size; text: root.text; color: Qt.rgba(root.color.r, root.color.g, root.color.b, 1) }
    }
}
