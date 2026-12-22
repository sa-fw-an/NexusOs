import qs.modules.common
import QtQuick

Text {
    id: root
    property bool animateChange: false
    property real animationDistanceX: 0
    property real animationDistanceY: 6

    renderType: Text.NativeRendering
    verticalAlignment: Text.AlignVCenter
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

    // motion tokens (was a literal 150 ms on InSine / OutSine): out on emphasized-accelerate,
    // in on emphasized-decelerate, fastEffects length each half, motion speed and Reduce motion apply.
    component Anim: NumberAnimation {
        property bool exiting: false
        target: root
        duration: Appearance.animation.motion.scaled(Appearance.animation.motion.fastEffects)
        easing.type: Easing.BezierSpline
        easing.bezierCurve: exiting ? Appearance.animationCurves.emphasizedAccel : Appearance.animationCurves.emphasizedDecel
    }

    Component.onCompleted: {
        textAnimationBehavior.originalX = root.x;
        textAnimationBehavior.originalY = root.y;
    }

    Behavior on text {
        id: textAnimationBehavior
        property real originalX: root.x
        property real originalY: root.y
        enabled: root.animateChange

        SequentialAnimation {
            alwaysRunToEnd: true
            ParallelAnimation {
                Anim {
                    property: "x"
                    to: textAnimationBehavior.originalX - root.animationDistanceX
                    exiting: true
                }
                Anim {
                    property: "y"
                    to: textAnimationBehavior.originalY - root.animationDistanceY
                    exiting: true
                }
                Anim {
                    property: "opacity"
                    to: 0
                    exiting: true
                }
            }
            PropertyAction {} // Tie the text update to this point (we don't want it to happen during the first slide+fade)
            PropertyAction {
                target: root
                property: "x"
                value: textAnimationBehavior.originalX + root.animationDistanceX
            }
            PropertyAction {
                target: root
                property: "y"
                value: textAnimationBehavior.originalY + root.animationDistanceY
            }
            ParallelAnimation {
                Anim {
                    property: "x"
                    to: textAnimationBehavior.originalX
                }
                Anim {
                    property: "y"
                    to: textAnimationBehavior.originalY
                }
                Anim {
                    property: "opacity"
                    to: 1
                }
            }
        }
    }
}
