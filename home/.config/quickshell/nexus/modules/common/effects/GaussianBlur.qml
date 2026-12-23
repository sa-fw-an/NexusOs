import QtQuick
import QtQuick.Window

// Same picture as Qt5Compat's GaussianBlur, with shaders compiled in advance. Qt5Compat builds each blur's shader
// while running, which keeps a whole shader compiler in memory (about 20 MB).
Item {
    id: root
    property var source: null
    property real radius: Math.floor(samples / 2)
    property int samples: 9
    property real deviation: (radius + 1) / 3.3333
    property bool transparentBorder: false
    property bool cached: false

    // for DropShadow
    property bool alphaOnly: false
    property color shade: "black"
    property real thickness: 0
    readonly property Item output: picture.output
    readonly property rect outputRect: picture.sourceRect
    readonly property int reach: Math.max(0, Math.floor(samples / 2))

    readonly property int padW: transparentBorder ? width + 2 * radius : width
    readonly property int padH: transparentBorder ? height + 2 * radius : height
    readonly property real dpr: Screen.devicePixelRatio
    readonly property real sigma: Math.max(0.00001, deviation)
    readonly property bool wide: radius !== reach || reach > 33
    // sample points and weights (qgfxshaderbuilder.cpp, qgfx_buildGaussSamplePoints)
    readonly property var points: {
        const g = x => Math.exp(-x * x / (2 * root.sigma * root.sigma));
        const odd = root.reach % 2 === 1, pos = new Array(16).fill(0), weight = new Array(16).fill(0);
        const pairs = root.wide ? 0 : Math.floor(root.reach / 2), side = g(1);
        const centre = odd ? [-side / (side + 1), side + 1, 1, side] : [0, 1, 0, 0];
        let sum = centre[1] + centre[3];
        for (let i = 0; i < pairs; i++) {
            const a = (i + 1) * 2 - (odd ? 0 : 1), wa = g(a), wb = g(a + 1), w = wa + wb;
            if (w <= 0) continue;
            pos[i] = (a * wa + (a + 1) * wb) / w;
            weight[i] = w;
            sum += 2 * w;
        }
        // a QML matrix takes its values row by row, the shader reads them column by column
        const m = v => Qt.matrix4x4(...v.map((_, k) => v[(k % 4) * 4 + Math.floor(k / 4)]));
        return { pairs: pairs, pos: m(pos), weight: m(weight.map(w => w / sum)),
                 centre: Qt.vector4d(centre[0], centre[1] / sum, centre[2], centre[3] / sum) };
    }

    component Pass: ShaderEffect {
        property real spread: root.reach > 0 ? root.radius / root.reach : 0
        property real alphaOnly: root.alphaOnly ? 1 : 0
        property real thickness: Math.max(0, Math.min(0.98, 1 - root.thickness * 0.98))
        property real pairs: root.points.pairs
        property vector4d centre: root.points.centre
        property matrix4x4 pairPos: root.points.pos
        property matrix4x4 pairWeight: root.points.weight
        property real reach: root.reach
        property real deviation: root.sigma
        fragmentShader: Shaders.url(root.wide ? "gauss_wide.frag" : "gauss.frag")
    }

    SourceTexture {
        id: picture
        input: root.source
        any: false
        sourceRect: root.transparentBorder ? Qt.rect(-root.radius, 0, root.padW, root.height) : Qt.rect(0, 0, 0, 0)
    }
    Pass {
        id: across
        width: root.transparentBorder ? root.padW : root.width
        height: root.height
        property Item source: picture.output
        property color color: "white"
        property vector2d dirstep: Qt.vector2d(1 / (root.padW * root.dpr), 0)
        layer.enabled: true
        layer.smooth: true
        layer.sourceRect: root.transparentBorder ? Qt.rect(0, -root.radius, width, root.padH) : Qt.rect(0, 0, 0, 0)
        visible: false
        blending: false
    }
    Pass {
        id: down
        x: root.transparentBorder ? -root.radius : 0
        y: x
        width: root.transparentBorder ? root.padW : root.width
        height: root.transparentBorder ? root.padH : root.height
        property Item source: across
        property color color: root.shade
        property vector2d dirstep: Qt.vector2d(0, 1 / (root.padH * root.dpr))
    }
    Loader { anchors.fill: down; active: root.cached; sourceComponent: ShaderEffectSource { sourceItem: down; hideSource: true } }
}
