// From caelestia-dots/shell, components/controls/FilledSlider.qml (GPL-3.0).
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import QtQuick
import QtQuick.Templates

// An upright slider; its handle shows a symbol, and the number while the value moves.
Slider {
    id: root
    required property string symbol
    property bool moving: false
    orientation: Qt.Vertical
    implicitWidth: 30
    implicitHeight: 150
    background: Rectangle {
        radius: width / 2
        color: Appearance.m3colors.m3surfaceContainerHigh
        Rectangle {
            width: parent.width
            y: root.handle.y
            height: parent.height - y
            radius: width / 2
            color: Appearance.m3colors.m3secondary
        }
    }
    handle: Rectangle {
        y: root.visualPosition * (root.availableHeight - height)
        implicitWidth: root.width
        implicitHeight: root.width
        radius: width / 2
        color: Appearance.m3colors.m3inverseSurface
        MaterialSymbol {
            anchors.centerIn: parent
            text: root.symbol
            iconSize: 18
            color: Appearance.m3colors.m3inverseOnSurface
            opacity: root.moving ? 0 : 1
            scale: root.moving ? 0.3 : 1
            Behavior on opacity { Anim { type: Anim.FastEffects } }
            Behavior on scale { Anim { type: Anim.FastEffects } }
        }
        StyledText {
            anchors.centerIn: parent
            text: Math.round(root.value * 100)
            font.pixelSize: Appearance.cardPx(12)
            color: Appearance.m3colors.m3inverseOnSurface
            opacity: root.moving ? 1 : 0
            scale: root.moving ? 1 : 0.3
            Behavior on opacity { Anim { type: Anim.FastEffects } }
            Behavior on scale { Anim { type: Anim.FastEffects } }
        }
    }
    onPressedChanged: if (root.pressed) root.moving = true; else calm.restart()
    onValueChanged: { root.moving = true; calm.restart(); }
    Timer { id: calm; interval: 500; onTriggered: if (!root.pressed) root.moving = false }
    Behavior on value { enabled: !root.pressed; Anim { type: Anim.StandardSmall } }
}
