import QtQuick
import qs.services
import qs.modules.ii.background.widgets.kit

// Icon button on a tile: plain until hover, like the Settings header buttons. primary = filled.
Rectangle {
    id: b
    required property Look look
    property string glyph: ""
    property bool primary: false
    property bool inverted: false        // on the ink title strip
    property int size: 34
    signal activated()
    property string label: ({ more_horiz: Translation.tr("Options"), settings: Translation.tr("Settings"), videocam: Translation.tr("Join the call"),
        skip_previous: Translation.tr("Previous"), skip_next: Translation.tr("Next"), pause: Translation.tr("Pause"), play_arrow: Translation.tr("Play") })[b.glyph] ?? ""
    Accessible.role: Accessible.Button
    Accessible.name: b.label
    Accessible.onPressAction: b.activated()
    width: size; height: size
    radius: look.ink ? 0 : size / 2
    readonly property color ink: primary ? look.accentText : inverted ? Kit.paper : look.fg
    readonly property bool held: mouse.pressed && mouse.containsMouse
    color: primary ? Qt.tint(look.accent, Qt.alpha(ink, held ? 0.2 : mouse.containsMouse ? 0.1 : 0))
        : mouse.containsMouse ? Qt.alpha(ink, (inverted ? 0.2 : 0.1) + (held ? 0.1 : 0)) : "transparent"
    border.width: look.ink && !primary && !inverted ? 1 : 0
    border.color: look.line
    opacity: enabled ? 1 : 0.4
    Behavior on color { ColorAnimation { duration: Kit.fast } }
    KitIcon {
        anchors.centerIn: parent
        text: b.glyph
        iconSize: Math.round(b.size * 0.6)
        color: b.ink
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: b.activated()
    }
}
