// SPDX-License-Identifier: GPL-3.0-only
// Ported from caelestia-dots/shell components/Anim.qml @ 466aaaf5bc9ce2adf73e590ca0f8f45f69d7f2a3 via NexusOS
// nexus/modules/common/motion/Anim.qml (provenance: ~/.config/nexusos/CREDITS.md). Separate-config copy:
// tokens come from Tokens.qml (tokens.json) instead of Appearance; same types, durations and curves, scaled by
// motionScale (Reduce motion = 0 = instant). `baseDuration` keeps a hand-tuned length that still obeys the scale.
// Keep identical in spotlight/, snap/ and mission/.
import QtQuick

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
        const m = Tokens.motion;
        if (type === Anim.FastSpatial) return m.fastSpatial;
        if (type === Anim.DefaultSpatial) return m.defaultSpatial;
        if (type === Anim.SlowSpatial) return m.slowSpatial;
        if (type === Anim.FastEffects) return m.fastEffects;
        if (type === Anim.DefaultEffects) return m.defaultEffects;
        if (type === Anim.SlowEffects) return m.slowEffects;
        if (type === Anim.EmphasizedDecel) return m.enter;
        if (type === Anim.EmphasizedAccel) return m.exit;
        if (type < Anim.StandardSmall || type > Anim.EmphasizedExtraLarge) return m.normal;
        return [m.small, m.normal, m.large, m.extraLarge][type % 4];
    }

    property var curve: {
        const c = Tokens.curves;
        if (type === Anim.FastSpatial) return c.expressiveFastSpatial;
        if (type === Anim.DefaultSpatial) return c.expressiveDefaultSpatial;
        if (type === Anim.SlowSpatial) return c.expressiveSlowSpatial;
        if (type === Anim.FastEffects) return c.expressiveFastEffects;
        if (type === Anim.DefaultEffects) return c.expressiveEffects;
        if (type === Anim.SlowEffects) return c.expressiveSlowEffects;
        if (type === Anim.EmphasizedDecel) return c.emphasizedDecel;
        if (type === Anim.EmphasizedAccel) return c.emphasizedAccel;
        if (type >= Anim.EmphasizedSmall && type <= Anim.EmphasizedExtraLarge) return c.emphasized;
        return c.standard;
    }

    // Reduce motion: movement is instant; fades (effect types, or an explicit opacity target) stay as a short linear fade
    readonly property bool isFade: type === Anim.FastEffects || type === Anim.DefaultEffects || type === Anim.SlowEffects
                                   || /opacity/i.test(String(anim.property))
    id: anim
    duration: Tokens.reduceMotion ? (isFade ? Tokens.reducedFade : 0) : Tokens.ms(baseDuration)
    easing.type: Tokens.reduceMotion && isFade ? Easing.Linear : Easing.BezierSpline
    easing.bezierCurve: curve
}
