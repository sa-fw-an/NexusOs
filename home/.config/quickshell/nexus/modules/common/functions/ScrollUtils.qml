pragma Singleton
import Quickshell

// NexusOS: ONE scroll rule for every value control (volume, brightness, sliders).
// "Up" always means more: fingers up on the touchpad, or the mouse wheel rolled up.
// The touchpad uses natural scrolling, which reverses its deltas, so a touchpad
// event (it carries pixel deltas; a mouse wheel does not) is flipped back here.
Singleton {
    id: root

    // +1 = increase, -1 = decrease, 0 = nothing
    function valueDirection(event): int {
        const touchpad = event.pixelDelta.y !== 0 || event.pixelDelta.x !== 0;
        let d = Math.abs(event.angleDelta.y) >= Math.abs(event.angleDelta.x) ? event.angleDelta.y : -event.angleDelta.x;
        if (touchpad) d = -d;
        return d > 0 ? 1 : d < 0 ? -1 : 0;
    }

    // signed amount in the same direction convention (for smooth controls)
    function valueDelta(event): real {
        const touchpad = event.pixelDelta.y !== 0 || event.pixelDelta.x !== 0;
        const d = event.angleDelta.y;
        return touchpad ? -d : d;
    }
}
