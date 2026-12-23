import QtQuick

// `source` with less colour: 0 = as it is, 1 = grey
Item {
    id: root
    property var source: null
    property real desaturation: 0
    property bool cached: false

    SourceTexture { id: picture; input: root.source; any: false; linear: root.source?.smooth ?? false }
    Loader { anchors.fill: parent; active: root.cached; sourceComponent: ShaderEffectSource { sourceItem: effect; hideSource: true } }
    ShaderEffect {
        id: effect
        anchors.fill: parent
        property Item source: picture.output
        property real desaturation: root.desaturation
        fragmentShader: Shaders.url("desaturate.frag")
    }
}
