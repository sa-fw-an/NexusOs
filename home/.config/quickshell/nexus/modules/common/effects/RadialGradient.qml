import QtQuick

// A gradient from the middle outwards
Item {
    id: root
    property bool cached: false
    property real horizontalOffset: 0
    property real verticalOffset: 0
    property real horizontalRadius: width
    property real verticalRadius: height
    property real angle: 0
    property Gradient gradient: Gradient {
        GradientStop { position: 0; color: "white" }
        GradientStop { position: 1; color: "black" }
    }

    ShaderEffectSource {
        id: strip
        sourceItem: Rectangle { width: 16; height: 256; gradient: root.gradient; smooth: true }
        smooth: true
        hideSource: true
        visible: false
    }
    Loader { anchors.fill: parent; active: root.cached; sourceComponent: ShaderEffectSource { sourceItem: effect; hideSource: true } }
    ShaderEffect {
        id: effect
        anchors.fill: parent
        property Item gradientImage: strip
        property point center: Qt.point(0.5 + root.horizontalOffset / width, 0.5 + root.verticalOffset / height)
        property real horizontalRatio: root.horizontalRadius > 0 ? width / (2 * root.horizontalRadius) : width * 16384
        property real verticalRatio: root.verticalRadius > 0 ? height / (2 * root.verticalRadius) : height * 16384
        property real turn: -root.angle / 360 * 2 * Math.PI
        property point matrixData: Qt.point(Math.sin(turn), Math.cos(turn))
        vertexShader: Shaders.url("radialgradient.vert")
        fragmentShader: Shaders.url("radialgradient_nomask.frag")
    }
}
