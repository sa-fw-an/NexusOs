import qs.modules.common
import qs.services
import QtQuick

Text {
    id: root
    property bool animateChange: false
    property real animationDistanceX: 0
    property real animationDistanceY: 6

    renderType: Text.NativeRendering
    // titles of windows, songs and messages come from outside: drawn as they are, never as HTML that could load a picture
    textFormat: Text.PlainText
    verticalAlignment: Text.AlignVCenter
    // left to itself a text goes to the side of its own script: Latin names in a turned window, Hebrew ones in a
    // window that is not turned, lay far from their icon
    horizontalAlignment: Translation.rightToLeft ? Text.AlignLeft : undefined
    property bool shouldUseNumberFont: /^\d+$/.test(root.text)
    property var defaultFont: shouldUseNumberFont ? Appearance.font.family.numbers : Appearance.font.family.main
    
    font {
        hintingPreference: Font.PreferDefaultHinting
        family: defaultFont
        pixelSize: Appearance?.font.pixelSize.small ?? 15
        variableAxes: shouldUseNumberFont ? ({}) : Appearance.font.variableAxes.main
    }
    color: Appearance?.m3colors.m3onBackground ?? "black"
    linkColor: Appearance?.m3colors.m3primary

    // motion tokens: out on emphasized-accelerate,
    // in on emphasized-decelerate, fastEffects length each half, motion speed and Reduce motion apply.
    component Anim: NumberAnimation {
        property bool exiting: false
        target: root
        duration: Appearance.animation.motion.scaled(Appearance.animation.motion.fastEffects)
        easing.type: Easing.BezierSpline
        easing.bezierCurve: exiting ? Appearance.animationCurves.emphasizedAccel : Appearance.animationCurves.emphasizedDecel
    }

    // moves an offset, never x / y: the item may be laid out again meanwhile
    property real changeX: 0
    property real changeY: 0
    transform: Translate { x: root.changeX; y: root.changeY }

    Behavior on text {
        enabled: root.animateChange

        SequentialAnimation {
            ParallelAnimation {
                Anim { property: "changeX"; to: -root.animationDistanceX; exiting: true }
                Anim { property: "changeY"; to: -root.animationDistanceY; exiting: true }
                Anim { property: "opacity"; to: 0; exiting: true }
            }
            PropertyAction {} // the text itself changes here, while nothing is visible
            PropertyAction { target: root; property: "changeX"; value: root.animationDistanceX }
            PropertyAction { target: root; property: "changeY"; value: root.animationDistanceY }
            ParallelAnimation {
                Anim { property: "changeX"; to: 0 }
                Anim { property: "changeY"; to: 0 }
                Anim { property: "opacity"; to: 1 }
            }
        }
    }
}
