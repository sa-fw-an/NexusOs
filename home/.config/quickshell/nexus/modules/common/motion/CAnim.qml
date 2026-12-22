// SPDX-License-Identifier: GPL-3.0-only
// Ported from caelestia-dots/shell components/CAnim.qml @ 466aaaf5bc9ce2adf73e590ca0f8f45f69d7f2a3
// (repo licence: GPL-3.0; the source file carries no header of its own). Provenance: ~/.config/nexusos/CREDITS.md.
// NexusOS changes: NexusOS duration token, scaled by Appearance.motionScale (Reduce motion: short linear fade);
// `baseDuration` overrides the length but keeps the scale.
import QtQuick
import qs.modules.common

ColorAnimation {
    property int baseDuration: Appearance.animation.motion.slowEffects
    // a colour change is an effect, so Reduce motion keeps a short linear fade (not instant)
    duration: Appearance.animation.motion.effect(baseDuration)
    easing.type: Appearance.reduceMotion ? Easing.Linear : Easing.BezierSpline
    easing.bezierCurve: Appearance.animationCurves.expressiveSlowEffects
}
