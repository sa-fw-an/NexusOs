// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/nihil/style/NGlass.qml): a pane of smoked glass with a bright edge. The blur under it is the
// compositor's, for layers named nexus-setup-*-blur (hypr/custom/rules.lua); on the lock screen the backdrop is blurred already.
import QtQuick

Item {
    id: root
    property real radius: Look.panel
    property color tint: Look.tint
    property real shade: 0.3 // low enough that the compositor does not blur the shadow
    property bool followPointer: false
    property point light: Qt.point(width * 0.5, -height * 0.4)
    readonly property real pad: 30
    HoverHandler {
        enabled: root.followPointer
        onPointChanged: if (hovered) root.light = point.position
    }
    ShaderEffect {
        x: -root.pad; y: -root.pad
        width: root.width + root.pad * 2; height: root.height + root.pad * 2
        visible: root.width > 0 && root.height > 0
        fragmentShader: Qt.resolvedUrl("glass.frag.qsb")
        readonly property size box: Qt.size(root.width, root.height)
        readonly property point lightPosition: root.light
        readonly property real pad: root.pad
        readonly property real radius: Math.max(0, Math.min(root.radius, root.width / 2, root.height / 2))
        readonly property real edgeLight: 1
        readonly property real edgeGlow: 1
        readonly property real grain: 0.25
        readonly property real activeGlow: 0
        readonly property real shadow: root.shade
        readonly property real material: 0
        readonly property real ribWidth: 14
        readonly property color tint: root.tint
        readonly property color highlight: "white"
        readonly property color highlightTint: "#dce6ff"
    }
}
