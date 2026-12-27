// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/ansi/style/TGauge.qml): a level read in cells.
import QtQuick
import QtQuick.Window

Item {
    id: root
    property real value: 0
    property bool hot: false // its cells warm up along the way
    property color tone: Tui.accent
    readonly property real shown: Math.max(0, Math.min(1, isNaN(value) ? 0 : value))
    readonly property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
    height: Tui.ch
    ShaderEffect {
        anchors.fill: parent
        property real kind: 1
        property real value: root.shown
        property real mark: -1
        property vector2d box: Qt.vector2d(Math.round(width * root.dpr), Math.round(height * root.dpr))
        property vector2d cell: Qt.vector2d(Tui.cw * root.dpr, Tui.ch * root.dpr)
        property color on: root.hot ? Tui.green : root.tone
        property color warm: root.hot ? Tui.yellow : root.tone
        property color end: root.hot ? Tui.red : root.tone
        property color off: Tui.track
        fragmentShader: Qt.resolvedUrl("gauge.frag.qsb")
    }
}
