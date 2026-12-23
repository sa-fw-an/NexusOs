import QtQuick
import "place.js" as Place

// One move, resize or add in progress: where it lands (`to`) and which neighbours give way (`moved`).
// Nothing is saved here; the drop saves exactly what is shown. Neighbours give way only after a pause
// on one place and return at once when it is left (Android Launcher3 `Workspace.java`, Apache-2.0: the rule).
QtObject {
    id: s
    property bool on: false
    property string mode: ""              // "move" | "size" | "keys" | "add"
    property string uid: ""
    property string screenName: ""
    property string size: ""              // mode size / keys / add: the size it gets
    property var frame: null
    property var others: []
    property var fixed: []
    property var from: null
    property var want: null
    property var cell: null
    property var to: null
    property var moved: ({})
    property bool push: false
    property int pauseMs: 300
    readonly property bool waits: mode === "move" || mode === "add"
    property Timer pause: Timer { interval: s.pauseMs; onTriggered: { s.push = true; s.solve(); } }

    // o: { mode, uid, screenName, size, frame, others, fixed, rect, isNew }
    function begin(o) {
        mode = o.mode; uid = o.uid; screenName = o.screenName ?? ""; size = o.size ?? "";
        frame = o.frame; others = o.others; fixed = o.fixed;
        from = o.isNew ? null : o.rect;
        want = o.rect;
        cell = o.isNew ? null : o.rect;
        to = o.isNew ? null : o.rect;
        moved = {};
        push = !waits;
        on = true;
    }
    function moveTo(x, y, w, h) {
        if (!on) return;
        want = { x: x, y: y, w: w ?? want.w, h: h ?? want.h };
        const c = Place.snap(want, frame, cell);
        if (Place.same(c, cell)) return;
        cell = c;
        if (waits) {
            // neighbours that already made room stay there while one of them would still be covered
            push = push && others.some(o => moved[o.uid] && Place.hits(c, o));
            if (push || Place.free(c, others)) pause.stop(); else pause.restart();
        }
        solve();
    }
    function solve() {
        const r = Place.drop(cell, others, fixed, frame, push, from);
        if (!Place.same(r?.to, to)) to = r?.to ?? null;
        const m = r?.moved ?? {};
        if (JSON.stringify(m) !== JSON.stringify(moved)) moved = m;
    }
    function step(dx, dy) { // to the next grid place that way; past the clock when it is in between
        const b = to ?? cell;
        for (let k = 1; k < 40; k++) {
            moveTo(b.x + k * dx * Place.STEP, b.y + k * dy * Place.STEP);
            if (to && (to.x - b.x) * dx + (to.y - b.y) * dy > 0) return;
        }
        moveTo(b.x, b.y);
    }
    function end() {
        pause.stop();
        on = false;
    }
}
