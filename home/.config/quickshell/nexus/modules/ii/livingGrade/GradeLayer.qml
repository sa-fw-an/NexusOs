import QtQuick
import qs
import qs.services
import qs.modules.common

/**
 * NexusOS Living desktop grade: one full-screen tint between the wallpaper and the desktop widgets
 * (loaded by modules/ii/background/Background.qml). Warm around sunset, cool and a little deeper at
 * night, nothing by day. Sunrise / sunset come from the Weather service (06:30 / 18:00 without data).
 *   Config livingGrade.enable (true), livingGrade.strength (1.0 = at most 8 % opacity).
 *   Cost: recomputed every 5 minutes, in steps (no animation, no per-frame work). The desktop layer
 *   is hidden under fullscreen apps and replaced while locked, and so is this.
 *
 * Named preset "Living grade" (the only hard-coded colours, as DESIGN.md allows for presets):
 *   golden #ff9e4a (sunset), night #1b2a6b (deep blue).
 */
Rectangle {
    id: root

    readonly property bool enabled_: Config.options.livingGrade?.enable ?? true
    readonly property real strength: Math.max(0, Math.min(1, Config.options.livingGrade?.strength ?? 1))
    readonly property color golden: "#ff9e4a"
    readonly property color night: "#1b2a6b"

    function mix(a, b, t) {
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, 1);
    }
    function clamp01(x) { return Math.max(0, Math.min(1, x)); }

    // { color, opacity } for a minute of the day
    function gradeAt(now) {
        const rise = Weather.minutesOf(Weather.data?.sunrise, 390);
        let set = Weather.minutesOf(Weather.data?.sunset, 1080);
        if (set < rise) set += 1440; // it sets after midnight (far north, summer)
        if (now < rise - 45) now += 1440; // still the evening before
        const maxA = 0.08 * root.strength;
        // phases (minutes): golden ramps in from set-75 to set, turns to night by set+90;
        // night holds until rise-45, then fades out by rise+60
        if (now >= set - 75 && now < set)
            return { c: root.golden, a: maxA * 0.85 * root.clamp01((now - (set - 75)) / 75) };
        if (now >= set && now < set + 90) {
            const t = (now - set) / 90;
            return { c: root.mix(root.golden, root.night, t), a: maxA * (0.85 + 0.15 * t) };
        }
        if (now >= rise - 45 && now < rise + 60)
            return { c: root.night, a: maxA * (1 - root.clamp01((now - (rise - 45)) / 105)) };
        if (now >= set + 90 || now < rise - 45)
            return { c: root.night, a: maxA };
        return { c: root.night, a: 0 }; // day
    }

    property var grade: ({ c: root.night, a: 0 })
    function recompute() {
        const d = new Date();
        root.grade = root.gradeAt(d.getHours() * 60 + d.getMinutes());
    }
    Timer {
        running: root.enabled_ // nothing is drawn under a fullscreen app (the desktop layer is hidden)
        interval: 300000 // stepwise, every 5 minutes
        repeat: true
        triggeredOnStart: true
        onTriggered: root.recompute()
    }
    Connections { // new sunrise/sunset data or settings: step at once
        target: Weather
        function onDataChanged() { root.recompute(); }
    }
    onStrengthChanged: recompute()

    color: root.grade.c
    opacity: (root.enabled_ && !GlobalStates.screenLocked) ? root.grade.a : 0
    visible: opacity > 0.001
}
