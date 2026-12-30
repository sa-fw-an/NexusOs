import qs.modules.common
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls
import qs.modules.common.motion
import qs.modules.common.widgets.states

/**
 * Material 3 switch. See https://m3.material.io/components/switch/overview
 */
Switch {
    id: root
    Accessible.name: root.text || Spoken.row(root)
    property real sizeScale: 0.75 // m3 default is 1 (huge); not `scale`, which would shadow Item.scale
    implicitHeight: 32 * root.sizeScale
    implicitWidth: 52 * root.sizeScale
    property color activeColor: Appearance?.colors.colPrimary ?? "#685496"
    property color inactiveColor: Appearance?.colors.colSurfaceContainerHighest ?? "#45464F"

    PointingHandInteraction {}

    Keys.onPressed: event => { // Enter as well as Space, like the buttons
        if (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) return;
        event.accepted = true;
        if (!event.isAutoRepeat) root.click();
    }

    // Custom track styling
    background: Rectangle {
        width: parent.width
        height: parent.height
        radius: Appearance?.rounding.full ?? 9999
        color: root.checked ? root.activeColor : root.inactiveColor
        border.width: 2 * root.sizeScale
        border.color: root.checked ? root.activeColor : Appearance.m3colors.m3outline

        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
        Behavior on border.color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }
        FocusRing {
            show: root.visualFocus
        }
    }

    // Thumb: NexusOS cookie (clock family). A circle while off that morphs into a 9-sided cookie when on
    // (ShapeCanvas morph, spring easing), grows while pressed, and turns a little as it travels.
    indicator: Item {
        id: thumb
        readonly property real size: (root.pressed || root.down) ? (28 * root.sizeScale) : root.checked ? (24 * root.sizeScale) : (16 * root.sizeScale)
        width: size
        height: size
        anchors.verticalCenter: parent.verticalCenter
        anchors.left: parent.left
        anchors.leftMargin: root.checked ? ((root.pressed || root.down) ? (22 * root.sizeScale) : 24 * root.sizeScale) : ((root.pressed || root.down) ? (2 * root.sizeScale) : 8 * root.sizeScale)

        MaterialShape {
            anchors.fill: parent
            implicitSize: thumb.size
            shape: root.checked ? MaterialShape.Shape.Cookie9Sided : MaterialShape.Shape.Circle
            color: root.checked ? Appearance.m3colors.m3onPrimary : Appearance.m3colors.m3outline
            rotation: root.checked ? 0 : -40
            Behavior on rotation {
                Anim { type: Anim.DefaultSpatial } // motion token
            }
            // its colour changes at once: fading it together with the track made both the same colour halfway
        }

        Behavior on anchors.leftMargin {
            Anim { type: Anim.FastSpatial }
        }
        Behavior on width {
            Anim { type: Anim.FastSpatial }
        }
        Behavior on height {
            Anim { type: Anim.FastSpatial }
        }
    }
}
