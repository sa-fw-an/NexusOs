// SPDX-License-Identifier: GPL-3.0-only
// Ported from caelestia-dots/shell components/CAnim.qml @ 466aaaf5 via NexusOS nexus/modules/common/motion/CAnim.qml
// (provenance: ~/.config/nexusos/CREDITS.md). Separate-config copy on Tokens.qml; scaled by motionScale.
// Keep identical in spotlight/, snap/ and mission/.
import QtQuick

ColorAnimation {
    property int baseDuration: Tokens.motion.slowEffects
    // Reduce motion: colour changes stay as a short linear fade
    duration: Tokens.reduceMotion ? Tokens.reducedFade : Tokens.ms(baseDuration)
    easing.type: Tokens.reduceMotion ? Easing.Linear : Easing.BezierSpline
    easing.bezierCurve: Tokens.curves.expressiveSlowEffects
}
