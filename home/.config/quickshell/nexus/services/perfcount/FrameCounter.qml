pragma Singleton
import QtQuick
import Quickshell

// NexusOS pass3 per-window rendered-frame counts while `perfProbe start` runs (FrameTap feeds it).
// Off by default: every FrameTap's connection is disabled while running is false, so this costs nothing.
Singleton {
    id: fc
    property bool running: false
    property var counts: ({})   // "name screen" -> frames (mutated in place: no change signals per frame)
    property var times: ({})    // "name screen" -> ms timestamps, newest 600 (perfProbe times <name>)
    function hit(key) {
        fc.counts[key] = (fc.counts[key] ?? 0) + 1;
        const t = fc.times[key] ?? (fc.times[key] = []);
        t.push(Date.now());
        if (t.length > 600) t.shift();
    }
}
