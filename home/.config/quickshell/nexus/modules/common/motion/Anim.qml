// SPDX-License-Identifier: GPL-3.0-only
// Ported from caelestia-dots/shell components/Anim.qml @ 466aaaf5bc9ce2adf73e590ca0f8f45f69d7f2a3
// (repo licence: GPL-3.0; the source file carries no header of its own). Provenance: ~/.config/nexusos/CREDITS.md.
// NexusOS changes: tokens come from Appearance.animation.motion / Appearance.animationCurves instead of the
// Caelestia.Config C++ plugin; durations are NexusOS-tuned and scaled by Appearance.motionScale
// (Settings > Typography & motion; Reduce motion: movement instant, *Effects types a short linear fade); two extra types (EmphasizedDecel / Accel)
// for enter / exit; `baseDuration` lets a caller keep a hand-tuned length that still obeys the motion scale.
import QtQuick
import qs.modules.common

NumberAnimation {
    enum Type {
        StandardSmall = 0,
        Standard,
        StandardLarge,
        StandardExtraLarge,
        EmphasizedSmall,
        Emphasized,
        EmphasizedLarge,
        EmphasizedExtraLarge,
        FastSpatial,
        DefaultSpatial,
        SlowSpatial,
        FastEffects,
        DefaultEffects,
        SlowEffects,
        EmphasizedDecel,
        EmphasizedAccel
    }

    property int type: Anim.DefaultSpatial

    property int baseDuration: {
        const m = Appearance.animation.motion;
        if (type === Anim.FastSpatial)
            return m.fastSpatial;
        if (type === Anim.DefaultSpatial)
            return m.defaultSpatial;
        if (type === Anim.SlowSpatial)
            return m.slowSpatial;
        if (type === Anim.FastEffects)
            return m.fastEffects;
        if (type === Anim.DefaultEffects)
            return m.defaultEffects;
        if (type === Anim.SlowEffects)
            return m.slowEffects;
        if (type === Anim.EmphasizedDecel)
            return m.enter;
        if (type === Anim.EmphasizedAccel)
            return m.exit;
        if (type < Anim.StandardSmall || type > Anim.EmphasizedExtraLarge)
            return m.normal;
        const sizes = [m.small, m.normal, m.large, m.extraLarge];
        return sizes[type % 4]; // 0-7 are the 4 standard + 4 emphasized sizes
    }

    property list<real> curve: {
        const c = Appearance.animationCurves;
        if (type === Anim.FastSpatial)
            return c.expressiveFastSpatial;
        if (type === Anim.DefaultSpatial)
            return c.expressiveDefaultSpatial;
        if (type === Anim.SlowSpatial)
            return c.expressiveSlowSpatial;
        if (type === Anim.FastEffects)
            return c.expressiveFastEffects;
        if (type === Anim.DefaultEffects)
            return c.expressiveEffects;
        if (type === Anim.SlowEffects)
            return c.expressiveSlowEffects;
        if (type === Anim.EmphasizedDecel)
            return c.emphasizedDecel;
        if (type === Anim.EmphasizedAccel)
            return c.emphasizedAccel;
        if (type >= Anim.EmphasizedSmall && type <= Anim.EmphasizedExtraLarge)
            return c.emphasized;
        return c.standard;
    }

    // the *Effects types are fades (opacity / colour): Reduce motion keeps them as a short linear
    // dissolve. Every other type moves something, so Reduce motion makes it instant.
    readonly property bool isEffect: type === Anim.FastEffects || type === Anim.DefaultEffects || type === Anim.SlowEffects

    duration: isEffect ? Appearance.animation.motion.effect(baseDuration) : Appearance.animation.motion.scaled(baseDuration)
    easing.type: isEffect && Appearance.reduceMotion ? Easing.Linear : Easing.BezierSpline
    easing.bezierCurve: curve
}
// deploy-train selftest 2026-12-10
