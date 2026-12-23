import QtQuick

// `source` cut out with the alpha of `maskSource`
Item {
    id: root
    property var source: null
    property var maskSource: null
    property bool cached: false
    property bool invert: false

    SourceTexture { id: picture; input: root.source }
    SourceTexture { id: mask; input: root.maskSource }
    Loader { anchors.fill: parent; active: root.cached; sourceComponent: ShaderEffectSource { sourceItem: effect; hideSource: true } }
    ShaderEffect {
        id: effect
        anchors.fill: parent
        property Item source: picture.output
        property Item maskSource: mask.output
        fragmentShader: Shaders.url(root.invert ? "opacitymask_invert.frag" : "opacitymask.frag")
    }
}
