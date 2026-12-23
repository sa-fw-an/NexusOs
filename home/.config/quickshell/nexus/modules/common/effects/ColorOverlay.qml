import QtQuick

// `source` tinted with `color`
Item {
    id: root
    property var source: null
    property color color: "transparent"
    property bool cached: false

    SourceTexture { id: picture; input: root.source; any: false; linear: root.source?.smooth ?? false }
    Loader { anchors.fill: parent; active: root.cached; sourceComponent: ShaderEffectSource { sourceItem: effect; hideSource: true } }
    ShaderEffect {
        id: effect
        anchors.fill: parent
        property Item source: picture.output
        property color color: root.color
        fragmentShader: Shaders.url("coloroverlay.frag")
    }
}
