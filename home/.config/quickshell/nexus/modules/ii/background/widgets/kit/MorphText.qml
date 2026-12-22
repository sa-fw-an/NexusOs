import QtQuick
import qs.modules.common
import qs.modules.common.widgets

// Text whose value morphs on change: dips and slides out, swaps, springs back in.
// Translate transform, so it is safe inside layouts and anchors. Defaults to the UI font.
StyledText {
    id: t
    property bool morph: true
    renderType: Text.QtRendering // stays crisp when a widget is scaled (S / L sizes)
    font.family: Kit.fontUi
    transform: Translate { id: shift; y: 0 }
    // NexusOS (T7, caelestia#2376): live numerals change every 2-5 s; a 0.5 s morph each time kept the
    // widget surfaces rendering ~25 % of the time. Morph at most once per 60 s; changes in between snap.
    // (the frame counter still measured 2.5 frames/s on an idle Server widget at a 10 s cooldown:
    // one ~25-frame morph every 10 s from the CPU % numeral.)
    property bool cooling: false
    Timer { id: morphCooldown; interval: 60000; onTriggered: t.cooling = false }
    Behavior on text {
        enabled: t.morph && !t.cooling
        SequentialAnimation {
            alwaysRunToEnd: true
            ScriptAction { script: { t.cooling = true; morphCooldown.restart(); } }
            ParallelAnimation {
                NumberAnimation { target: t; property: "opacity"; to: 0; duration: Appearance.animation.motion.effect(90); easing.type: Easing.InCubic }
                NumberAnimation { target: shift; property: "y"; to: -4; duration: Appearance.animation.motion.scaled(90); easing.type: Easing.InCubic }
            }
            PropertyAction {}
            PropertyAction { target: shift; property: "y"; value: 4 }
            ParallelAnimation {
                NumberAnimation { target: t; property: "opacity"; to: 1; duration: Kit.med; easing.type: Easing.OutCubic }
                NumberAnimation { target: shift; property: "y"; to: 0; duration: Kit.slow; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
            }
        }
    }
}
