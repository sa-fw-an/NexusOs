// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/iris/widgets/FaceArea.qml and IrisFaceData.qml): a smooth line through the values, its colour fading under it.
import QtQuick
import QtQuick.Shapes
import ".."

Item {
    id: root
    required property Look look
    property var levels: [] // 0 at the foot, 1 at the top
    property color tint: look.accent
    property bool centred: false // a value stands in the middle of its slot, not at its edge
    readonly property real base: height - 1
    readonly property int count: levels.length
    function xOf(i: int): real { return centred ? (i + 0.5) / Math.max(1, count) * width : i / Math.max(1, count - 1) * width; }
    function yOf(i: int): real { return base - 2 - Math.max(0, Math.min(1, levels[i] ?? 0)) * (base - 5); }
    // monotone cubic: never higher or lower than the values themselves
    readonly property string line: {
        if (count < 2 || width <= 0 || height <= 0) return "";
        const p = levels.map((v, i) => [xOf(i), yOf(i)]), d = [], m = [];
        for (let i = 0; i < count - 1; i++) d.push((p[i + 1][1] - p[i][1]) / Math.max(0.001, p[i + 1][0] - p[i][0]));
        m.push(d[0]);
        for (let i = 1; i < count - 1; i++) m.push(d[i - 1] * d[i] <= 0 ? 0 : (d[i - 1] + d[i]) / 2);
        m.push(d[count - 2]);
        for (let i = 0; i < count - 1; i++) {
            if (d[i] === 0) { m[i] = 0; m[i + 1] = 0; continue; }
            const a = m[i] / d[i], b = m[i + 1] / d[i], h = a * a + b * b;
            if (h > 9) { const t = 3 / Math.sqrt(h); m[i] = t * a * d[i]; m[i + 1] = t * b * d[i]; }
        }
        let s = centred ? `M 0 ${p[0][1]} L ${p[0][0]} ${p[0][1]}` : `M ${p[0][0]} ${p[0][1]}`;
        for (let i = 0; i < count - 1; i++) {
            const dx = (p[i + 1][0] - p[i][0]) / 3;
            s += ` C ${p[i][0] + dx} ${p[i][1] + m[i] * dx} ${p[i + 1][0] - dx} ${p[i + 1][1] - m[i + 1] * dx} ${p[i + 1][0]} ${p[i + 1][1]}`;
        }
        return centred ? s + ` L ${width} ${p[count - 1][1]}` : s;
    }
    Shape {
        anchors.fill: parent
        visible: root.line !== ""
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: "transparent"
            fillGradient: LinearGradient {
                x1: 0; x2: 0; y2: root.base
                y1: Math.min(...root.levels.map((v, i) => root.yOf(i)), root.base)
                GradientStop { position: 0; color: Qt.alpha(root.tint, 0.3) }
                GradientStop { position: 1; color: Qt.alpha(root.tint, 0) }
            }
            PathSvg { path: root.line === "" ? "" : `${root.line} L ${root.width} ${root.base} L 0 ${root.base} Z` }
        }
        ShapePath { strokeColor: root.tint; strokeWidth: 2; capStyle: ShapePath.RoundCap; joinStyle: ShapePath.RoundJoin; fillColor: "transparent"; PathSvg { path: root.line } }
    }
}
