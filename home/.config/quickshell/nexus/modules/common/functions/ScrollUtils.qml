pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// ONE scroll rule for every value control (volume, brightness, sliders).
// "Up" always means more: fingers up on the touchpad, or the mouse wheel rolled up.
// Natural scrolling (Settings, Mouse & Touchpad; one switch each for touchpad and mouse) reverses the deltas, so
// such an event is flipped back here.
Singleton {
    id: root

    // Only fingers begin and end a scroll (phase); a notch of the wheel has none. Pixel deltas alone say nothing: from Qt
    // 6.12 on they come with the wheel too (qtbase d19bd66b4), and every mouse was taken for a touchpad: the wrong way
    // round, and notches lost. Same rule as DankMaterialShell's WheelInput.js (MIT).
    function fromTouchpad(event): bool {
        return event.phase !== Qt.NoScrollPhase && (event.pixelDelta.y !== 0 || event.pixelDelta.x !== 0);
    }

    // The two switches, as Hyprland has them now; asked again when Settings has written its file
    property bool fingersNatural: true
    property bool wheelNatural: false
    function natural(event): bool { return root.fromTouchpad(event) ? root.fingersNatural : root.wheelNatural; }
    Process {
        id: ask
        running: true
        command: ["sh", "-c", "for o in input:touchpad:natural_scroll input:natural_scroll; do hyprctl -j getoption $o | grep -qE '\"(bool|int)\": (true|1)\\b' && echo 1 || echo 0; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const v = text.trim().split("\n");
                if (v.length === 2) { root.fingersNatural = v[0] === "1"; root.wheelNatural = v[1] === "1"; }
            }
        }
    }
    Timer { id: askSoon; interval: 600; onTriggered: ask.running = true }
    FileView {
        path: Quickshell.env("HOME") + "/.config/hypr/custom/settings-ui.lua"
        watchChanges: true
        printErrors: false
        onFileChanged: { reload(); askSoon.restart(); }
    }

    // how far, + = more; along the axis the hand moved most
    function valueTravel(event): real {
        const d = Math.abs(event.angleDelta.y) >= Math.abs(event.angleDelta.x) ? event.angleDelta.y : -event.angleDelta.x;
        return root.natural(event) ? -d : d;
    }

    // A control on a page that scrolls leaves the wheel to the page: scrolling past a slider must not change it. (Qt's
    // own controls ignore the wheel, wheelEnabled false; Kirigami's WheelHandler covers the page's controls while it
    // scrolls.) Everywhere else, in the bar, the Dashboard and the pop-ups, the wheel sets the value.
    function inPage(item): bool {
        for (let p = item?.parent ?? null; p; p = p.parent)
            // Flickable, ListView, GridView; not the sideways pager inside a SwipeView, which has no use for the wheel
            if (p.flickableDirection !== undefined && p.orientation !== Qt.Horizontal) return true;
        return false;
    }

    // One tab, month or place per notch of the wheel. A touchpad sends dozens of small events in one swipe: 120 units of
    // travel are a step, at most one each 150 ms (after Workspaces.qml, from noctalia). `key` is what is being moved: it
    // stays the same until the wheel rests for 400 ms, also when something else slides under the pointer meanwhile.
    // +1 = wheel up, -1 = wheel down, 0 = nothing yet.
    property var gesture: ({})
    function steps(group, key, event): int {
        const now = Date.now(), dy = event.angleDelta.y;
        const touchpad = root.fromTouchpad(event);
        let g = root.gesture;
        if (g.group !== group || now - g.at > 400) root.gesture = g = { group: group, key: key, sum: 0, stepAt: 0 };
        g.at = now;
        if (dy === 0 || (touchpad && now - g.stepAt < 150)) return 0;
        if (g.sum * dy < 0) g.sum = 0; // turned round
        g.sum += dy;
        const n = touchpad ? Math.sign(Math.trunc(g.sum / 120)) : Math.trunc(g.sum / 120);
        if (n !== 0) { g.sum = touchpad ? 0 : g.sum - n * 120; g.stepAt = now; }
        return n;
    }

    // Whole steps of a value (volume, brightness, a slider): + = more, 0 = nothing yet. One per notch of the wheel; on a
    // touchpad one per `travel` units, as many as the fingers cover. A sideways or empty event counts nothing.
    property var amount: ({})
    function amounts(group, event, travel = 120): int {
        const now = Date.now(), d = root.valueDelta(event), step = root.fromTouchpad(event) ? travel : 120;
        let g = root.amount;
        if (g.group !== group || now - g.at > 400) root.amount = g = { group: group, sum: 0 };
        g.at = now;
        if (g.sum * d < 0) g.sum = 0; // turned round
        g.sum += d;
        const n = Math.trunc(g.sum / step);
        g.sum -= n * step;
        return n;
    }

    // signed amount in the same direction convention (for smooth controls)
    function valueDelta(event): real {
        const d = event.angleDelta.y;
        return root.natural(event) ? -d : d;
    }
}
