import QtQuick
import qs.modules.common
import qs.modules.ii.background.widgets.kit

// Two digits in the clock's bubble font (expressive, black weight); each morphs on its own.
Row {
    id: digits
    property string text: "00"
    property color tint: Kit.c.colOnPrimaryContainer
    property int big: 88
    property bool ink: false // Ink skin card variant: monospace, tighter (shares the name with desk/BigDigits)
    spacing: 0
    function enterAt(i) { drop.delay = i * 60; drop.restart(); }
    transform: Translate { id: rise; y: 0 }
    SequentialAnimation {
        id: drop
        property int delay: 0
        PropertyAction { target: digits; property: "opacity"; value: 0 }
        PropertyAction { target: rise; property: "y"; value: 12 }
        PauseAnimation { duration: drop.delay }
        ParallelAnimation {
            NumberAnimation { target: digits; property: "opacity"; to: 1; duration: Appearance.animation.motion.effect(260); easing.type: Easing.OutCubic }
            NumberAnimation { target: rise; property: "y"; to: 0; duration: Appearance.animation.motion.scaled(320); easing.type: Easing.OutCubic }
        }
    }
    Repeater {
        model: 2
        delegate: MorphText {
            required property int index
            text: digits.text.charAt(index)
            visible: index < digits.text.length // 1 to 9 o'clock stay centred
            font.family: digits.ink ? Kit.fontMono : Appearance.font.family.expressive
            font.pixelSize: digits.ink ? 76 : digits.big
            font.weight: digits.ink ? Font.Bold : Font.Black
            color: digits.tint
            horizontalAlignment: Text.AlignHCenter
            width: digits.ink ? 50 : digits.big * 0.62 + Appearance.font.digitSpacing(digits.big) // "4" is 0.6 wide
        }
    }
}
