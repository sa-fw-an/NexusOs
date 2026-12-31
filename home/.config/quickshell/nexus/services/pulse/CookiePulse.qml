pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services.media
import qs.modules.common

/**
 * NexusOS Cookie Pulse: one shared, smoothed "bass" value so cookies can breathe with the music.
 * Built on AudioLevels (the shell's single cava; this never starts another) - frames arrive at
 * AudioLevels' rate (15 fps, 24 while a big visualiser holds fullRateUsers).
 *
 * API
 *   property real bass      0..1, low-band energy (bars 0-3, soft-kneed), smoothed with a fast
 *                           attack (~40 ms) and slow release (~300 ms). 0 while inactive.
 *   property bool active    audio is flowing AND at least one consumer is on screen
 *   property int consumers  do `CookiePulse.consumers++` while your pulsing item is visible and
 *                           `--` when it hides (or use acquire()/release()). No consumer = no work.
 *   signal frame()          after each bass update (drive motion from it, not from timers)
 *
 * Use it gently: scale = 1 + bass * 0.015 (clock faces) up to 0.04 (small cookies / art), and add
 *   Behavior on scale { Anim { type: Anim.StandardSmall; baseDuration: 66 } }   // glide between 15 fps frames
 * Never pulse while the screen is off, hidden, or under a fullscreen app (just release()).
 */
Singleton {
    id: root

    property int consumers: 0
    function acquire() { root.consumers += 1; }
    function release() { root.consumers = Math.max(0, root.consumers - 1); }

    readonly property bool active: AudioLevels.active && AudioLevels.flowing && root.consumers > 0 && !Appearance.reduceMotion
    property real bass: 0
    signal frame()

    readonly property real attackMs: 40
    readonly property real releaseMs: 300
    property double lastAt: 0
    property real debugLow: 0 // last raw low-band value (nightServer state)

    onActiveChanged: if (!active) { root.bass = 0; root.lastAt = 0; }

    Connections {
        target: AudioLevels
        enabled: root.active
        function onFrame() {
            const b = AudioLevels.bars;
            if (!b || b.length < 4) return;
            const raw = (b[0] + b[1] + b[2] + b[3]) / 4;
            root.debugLow = Math.round(raw * 100) / 100;
            const target = Math.max(0, Math.min(1, (raw - 0.12) / 0.7)); // soft knee: ignore the floor
            const now = Date.now();
            const dt = root.lastAt > 0 ? Math.min(250, now - root.lastAt) : 66;
            root.lastAt = now;
            const tau = target > root.bass ? root.attackMs : root.releaseMs;
            const k = 1 - Math.exp(-dt / tau);
            root.bass += (target - root.bass) * k;
            if (root.bass < 0.002) root.bass = 0;
            root.frame();
        }
    }
}
