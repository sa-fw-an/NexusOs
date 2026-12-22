import QtQuick
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.background.widgets.kit

// A floating sine-cookie like the desktop clock's: same SineCookie, same drop shadow, same
// container colours. Its edge wave grows with `value` (0..1), so load is visible at a glance.
// Big numeral in the clock's numeral font, small label under it.
Item {
    id: blob
    property real size: 140
    property real sides: 9
    property real value: 0
    property string numeral: ""
    property string unit: ""
    property string label: ""
    property real numeralScale: 0.30
    property color fill: Kit.c.colPrimaryContainer
    // C14: was `onFill` (an on+Capital name is read as a signal handler); glyph/text colour on the fill
    property color inkColor: Kit.c.colOnPrimaryContainer
    property bool spin: Config.options.background.widgets.clock.cookie.constantlyRotate
    property bool live: true
    implicitWidth: size
    implicitHeight: size

    // entrance (driven by the parent's enter())
    // Cookie Pulse: breathe with the bass (GPU transform only)
    transform: [
        Translate { id: rise; y: 0 },
        Scale {
            readonly property real amt: blob.size >= 150 ? 0.015 : 0.03   // clock faces 1.5 %, small cookies 3 %
            origin.x: blob.width / 2; origin.y: blob.height / 2
            xScale: 1 + amt * Kit.bass; yScale: xScale
            Behavior on xScale { NumberAnimation { duration: 66 } }
        }
    ]
    function enterAt(i) { pop.delay = i * 60; pop.restart(); }
    SequentialAnimation {
        id: pop
        property int delay: 0
        PropertyAction { target: blob; property: "opacity"; value: 0 }
        PropertyAction { target: blob; property: "scale"; value: 0.82 }
        PropertyAction { target: rise; property: "y"; value: 14 }
        PauseAnimation { duration: pop.delay }
        ParallelAnimation {
            NumberAnimation { target: blob; property: "opacity"; to: 1; duration: Appearance.animation.motion.effect(260); easing.type: Easing.OutCubic }
            NumberAnimation { target: rise; property: "y"; to: 0; duration: Appearance.animation.motion.scaled(320); easing.type: Easing.OutCubic }
            NumberAnimation { target: blob; property: "scale"; to: 1; duration: Appearance.animation.motion.scaled(320); easing.type: Easing.OutBack; easing.overshoot: 1.4 }
        }
    }

    SineCookie {
        id: cookie
        visible: false // drawn by the shadow, exactly like CookieClock
        anchors.fill: parent
        implicitSize: blob.size
        sides: blob.sides
        color: blob.fill
        renderPoints: 180
        // the wave depth follows the load, in half-pixel steps: the outline is re-tessellated only
        // when the step changes (never per frame); a cheap scale "breath" carries the motion instead
        amplitude: Math.round((blob.size / 60 + blob.size / 22 * Math.min(1, Math.max(0, blob.value))) * 2) / 2
        // NexusOS (T7): breathe only on a meaningful change (>= 2 px of wave), not on every sample
        property real breathedAt: amplitude
        onAmplitudeChanged: if (Math.abs(amplitude - breathedAt) >= 2) { breathedAt = amplitude; breath.restart(); }
        Behavior on color { ColorAnimation { duration: Appearance.animation.motion.effect(260); easing.type: Easing.OutCubic } }
    }
    SequentialAnimation {
        id: breath
        NumberAnimation { target: shadow; property: "scale"; to: 1.035; duration: Appearance.animation.motion.scaled(140); easing.type: Easing.OutCubic }
        NumberAnimation { target: shadow; property: "scale"; to: 1; duration: Appearance.animation.motion.scaled(260); easing.type: Easing.OutBack; easing.overshoot: 2 }
    }
    StyledDropShadow {
        id: shadow
        target: cookie
        RotationAnimation on rotation {
            running: blob.spin && blob.live && !Appearance.reduceMotion // ambient loop off under Reduce motion
            duration: 40000
            from: 0; to: 360
            loops: Animation.Infinite
        }
    }

    Column {
        anchors.centerIn: parent
        spacing: -2
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            MorphText {
                id: num
                text: blob.numeral
                font.family: Appearance.font.family.expressive
                font.pixelSize: Math.round(blob.size * blob.numeralScale)
                font.weight: Font.Black
                color: blob.inkColor
            }
            KitText {
                anchors.baseline: num.baseline
                text: blob.unit
                font.family: Appearance.font.family.expressive
                font.pixelSize: Math.round(blob.size * 0.12)
                font.weight: Font.Bold
                color: blob.inkColor
                opacity: 0.8
            }
        }
        KitText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: blob.label
            font.pixelSize: Math.max(11, Math.round(blob.size * 0.085))
            font.weight: Font.DemiBold
            color: blob.inkColor
            opacity: 0.85
        }
    }
}
