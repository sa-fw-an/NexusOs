import qs.modules.common
import QtQuick
import qs.modules.common.effects

// The wave that runs over a button from where it was pressed. Lies in the button's background, which clips it.
Item {
    id: root
    property color color
    property int duration: 1200
    readonly property bool flat: Appearance.reduceMotion // the whole button at once, nothing spreads
    readonly property bool showing: visible && opacity > 0
    property real spread: 0
    width: flat ? parent.width : spread
    height: flat ? parent.height : spread
    opacity: 0
    visible: width > 0 && height > 0

    // x and y in the button, `reach` its width
    function start(x, y, reach) {
        const top = parent.y, end = top + parent.height;
        wave.x = x;
        wave.y = y - top;
        wave.radius = Math.hypot(reach, Math.max(Math.abs(top), Math.abs(end)));
        fading.complete();
        if (root.flat) {
            root.x = root.y = 0;
            root.opacity = 1;
        } else wave.restart();
    }
    function fade() { fading.restart(); }

    NumberAnimation {
        id: fading
        target: root
        property: "opacity"
        to: 0
        duration: Appearance.animation.motion.effect(Appearance.animation.motion.slowEffects)
        easing.type: Easing.Linear
        onStopped: if (root.opacity === 0) wave.stop()
    }
    SequentialAnimation {
        id: wave
        property real x
        property real y
        property real radius
        PropertyAction { target: root; property: "x"; value: wave.x }
        PropertyAction { target: root; property: "y"; value: wave.y }
        PropertyAction { target: root; property: "opacity"; value: 1 }
        NumberAnimation {
            target: root
            property: "spread"
            from: 0
            to: wave.radius * 2
            duration: root.duration
            easing.type: Appearance.animation.elementMoveEnter.type
            easing.bezierCurve: Appearance.animationCurves.standardDecel
        }
    }
    RadialGradient {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0.0; color: root.color }
            GradientStop { position: 0.3; color: root.color }
            GradientStop { position: 0.5; color: root.flat ? root.color : Qt.alpha(root.color, 0) }
        }
    }
    transform: Translate {
        x: root.flat ? 0 : -root.width / 2
        y: root.flat ? 0 : -root.height / 2
    }
}
