.pragma library
// Which zones are still free after a window was snapped (Snap Assist), pure geometry: tests/window-snap.test.mjs.
// Rule of Windows 11 and KWin: a zone that another snapped window already fills is not offered again, and a window
// that stands in its zone is not on offer. "Snapped" is read off the screen, not remembered: the shell may have been
// restarted, or the window moved by hand since. Boxes are { x, y, w, h }.

const NEAR = 16;       // px an edge may be off and still count as standing on the zone's edge
const BAR = 40;        // the title bar above a window's content box

function overlap(a, b) {
    const w = Math.min(a.x + a.w, b.x + b.w) - Math.max(a.x, b.x), h = Math.min(a.y + a.h, b.y + b.h) - Math.max(a.y, b.y);
    return w > 0 && h > 0 ? w * h : 0;
}
// a window fills a zone: it covers it and stands on at least three of its edges (the fourth may stick out: a left half
// over the upper left quarter, or an app whose smallest size is wider than the zone)
function fills(win, zone) {
    const box = { x: win.x, y: win.y - BAR, w: win.w, h: win.h + BAR };
    if (overlap(box, zone) < 0.85 * zone.w * zone.h) return false;
    const near = (a, b) => Math.abs(a - b) <= NEAR;
    return near(win.x, zone.x) + near(win.x + win.w, zone.x + zone.w) + near(win.y + win.h, zone.y + zone.h)
        + (win.y - zone.y >= -NEAR && win.y - zone.y <= BAR + NEAR) >= 3;
}
function halves(z) {   // the two halves of a zone along its longer side in fractions (a screen half -> its quarters)
    return z[3] >= z[2] ? [[z[0], z[1], z[2], z[3] / 2], [z[0], z[1] + z[3] / 2, z[2], z[3] / 2]]
                        : [[z[0], z[1], z[2] / 2, z[3]], [z[0] + z[2] / 2, z[1], z[2] / 2, z[3]]];
}
// own: the zone just used; zones: the others (fractions); wins: [{ id, x, y, w, h }]; rect(zone) -> box on the screen
// -> { zones: still free, wins: ids that may be offered }
function free(own, zones, wins, rect) {
    const me = rect(own), used = {};
    // a window that lies under the one just placed is not beside it: a large one behind everything takes no zone
    const beside = wins.filter(w => overlap(w, me) < 0.25 * me.w * me.h);
    const taken = z => {
        const r = rect(z), by = beside.filter(w => fills(w, r));
        for (const w of by) used[w.id] = true;
        return by.length > 0;
    };
    const out = [];
    for (const z of zones) {
        if (taken(z)) continue;
        const parts = z[2] * z[3] >= 0.45 ? halves(z) : [], left = parts.filter(p => !taken(p));
        out.push(...(left.length < parts.length ? left : [z]));
    }
    return { zones: out, wins: wins.filter(w => !used[w.id]).map(w => w.id) };
}
