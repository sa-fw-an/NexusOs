.pragma library
// Where desktop widgets land. Plain functions, no state: tests in ~/.config/nexusos/tests/place.test.mjs.
//
// Rects are { x, y, w, h }. A frame `f` (see frame()) is one screen with its margins and grid.
// Every answer is computed from the layout as it was when the drag began, never from the last preview,
// so a preview can always be taken back (react-grid-layout `resolveDrag.ts`, MIT, same rule).
// A covered neighbour of the same size swaps when more than half of it is covered (gridstack.js, MIT).

const CELL = 160, GAP = 16, STEP = (CELL + GAP) / 2, SIDE = 16;

function frame(W, H, top, bottom, left = 0, right = 0) { // top / bottom: first and last free pixel margins (bar, Dock); left / right: a bar at the side
    return { W: W, H: H, top: top, bottom: bottom, left: left, right: right, ox: left + SIDE + ((W - left - right - 2 * SIDE + GAP) % STEP) / 2 };
}
function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)); }
function hits(a, b) { return a.x < b.x + b.w + GAP && b.x < a.x + a.w + GAP && a.y < b.y + b.h + GAP && b.y < a.y + a.h + GAP; }
function same(a, b) { return !!a && !!b && a.x === b.x && a.y === b.y && a.w === b.w && a.h === b.h; }
function free(r, fixed) { return !fixed.some(o => hits(r, o)); }
function spots(w, h, f) {
    return { cols: Math.floor((f.W - f.right - f.ox - SIDE - w) / STEP), rows: Math.floor((f.H - f.top - f.bottom - h) / STEP) };
}
function at(c, r, w, h, f) { return { x: Math.round(f.ox + STEP * c), y: f.top + STEP * r, w: w, h: h }; }

// The grid place under r. `last` (the place shown now) is kept until r is 12 px past the middle, so the
// outline does not flicker between two places.
function snap(r, f, last) {
    const n = spots(r.w, r.h, f);
    const pick = (v, max, old) => {
        const near = clamp(Math.round(v), 0, Math.max(0, max));
        return old >= 0 && old <= max && Math.abs(near - old) === 1 && Math.abs(v - old) < 0.5 + 12 / STEP ? old : near;
    };
    const has = last && last.w === r.w && last.h === r.h;
    return at(pick((r.x - f.ox) / STEP, n.cols, has ? Math.round((last.x - f.ox) / STEP) : -1),
              pick((r.y - f.top) / STEP, n.rows, has ? Math.round((last.y - f.top) / STEP) : -1), r.w, r.h, f);
}
// The free grid place nearest to r, or null when the screen has none.
function nearest(r, fixed, f) {
    const first = snap(r, f), n = spots(r.w, r.h, f);
    if (n.cols < 0 || n.rows < 0) return null;
    if (free(first, fixed)) return first;
    let best = null, dist = Infinity;
    for (let c = 0; c <= n.cols; c++) for (let q = 0; q <= n.rows; q++) {
        const p = at(c, q, r.w, r.h, f), d = (p.x - r.x) * (p.x - r.x) + (p.y - r.y) * (p.y - r.y);
        if (d < dist && free(p, fixed)) { dist = d; best = p; }
    }
    return best;
}
function covered(a, b) { // share of b under a
    const w = Math.min(a.x + a.w, b.x + b.w) - Math.max(a.x, b.x), h = Math.min(a.y + a.h, b.y + b.h) - Math.max(a.y, b.y);
    return w > 0 && h > 0 ? w * h / (b.w * b.h) : 0;
}

// Is enough of `box` to be seen beside the windows `wins` ([{ x, y, w, h }]) that it should go on working? Asked at 8 x 8 points.
function inView(box, wins) {
    let open = 0;
    for (let i = 0; i < 8; i++) for (let k = 0; k < 8; k++) {
        const x = box.x + (i + 0.5) * box.w / 8, y = box.y + (k + 0.5) * box.h / 8;
        if (!wins.some(r => x >= r.x && x < r.x + r.w && y >= r.y && y < r.y + r.h)) open++;
    }
    return open > 16;
}

// Put `want` down among `others` ([{ uid, x, y, w, h }]); `fixed` never moves (the clock).
// push false: the nearest free place, nobody moves. push true: the place itself, covered neighbours give way.
// Only covered neighbours move, each to the nearest free place. If one of them has no place left, nobody
// moves and the nearest free place is the answer. `from`: where the widget was (for the swap).
// Returns { to, moved: { uid: { x, y } } }, or null when there is no room at all.
function drop(want, others, fixed, f, push, from, last) {
    const n = spots(want.w, want.h, f), place = snap(want, f, last);
    if (n.cols < 0 || n.rows < 0) return null;
    if (push && free(place, fixed)) {
        const hit = others.filter(o => hits(place, o));
        if (hit.length === 0) return { to: place, moved: {} };
        const taken = fixed.concat(others.filter(o => !hit.includes(o)), [place]), moved = {};
        if (hit.length === 1 && from && hit[0].w === from.w && hit[0].h === from.h && covered(place, hit[0]) > 0.5) {
            const back = { x: from.x, y: from.y, w: from.w, h: from.h };
            if (free(back, taken)) { moved[hit[0].uid] = { x: back.x, y: back.y }; return { to: place, moved: moved }; }
        }
        hit.sort((a, b) => b.w * b.h - a.w * a.h || a.y - b.y || a.x - b.x); // the largest is the hardest to place
        let ok = true;
        for (const o of hit) {
            const p = nearest(o, taken, f);
            if (!p) { ok = false; break; }
            taken.push(p);
            moved[o.uid] = { x: p.x, y: p.y };
        }
        if (ok) return { to: place, moved: moved };
    }
    const p = free(place, fixed.concat(others)) ? place : nearest(want, fixed.concat(others), f);
    return p ? { to: p, moved: {} } : null;
}

// A place kept on another screen size: the distance to the nearest edges stays (KDE Plasma does the same).
function carry(r, W0, H0, f) {
    if (W0 === f.W && H0 === f.H) return { x: r.x, y: r.y, w: r.w, h: r.h };
    return { x: r.x + r.w / 2 > W0 / 2 ? f.W - (W0 - r.x) : r.x, y: r.y + r.h / 2 > H0 / 2 ? f.H - (H0 - r.y) : r.y, w: r.w, h: r.h };
}
// The whole layout for one screen. items: [{ uid, x, y, w, h, smaller: [{ size, w, h }] }] in saved order.
// First everyone whose place is free keeps it, then the rest go to the nearest free place, in a smaller
// size when nothing else fits, and at last everyone in the smallest. Without any room a widget stays where it is (never hidden) with full: true.
function layout(items, fixed, f) {
    const taken = fixed.slice(), out = {}, rest = [];
    for (const i of items) {
        const p = snap(i, f), n = spots(i.w, i.h, f);
        if (n.cols >= 0 && n.rows >= 0 && free(p, taken)) { taken.push(p); out[i.uid] = { x: p.x, y: p.y }; } else rest.push(i);
    }
    for (const i of rest) {
        let p = nearest(i, taken, f), size;
        for (const s of i.smaller ?? []) {
            if (p) break;
            p = nearest({ x: i.x, y: i.y, w: s.w, h: s.h }, taken, f);
            if (p) size = s.size;
        }
        if (p) taken.push(p);
        const q = p ?? snap(i, f);
        out[i.uid] = { x: q.x, y: q.y };
        if (size) out[i.uid].size = size;
        if (!p) out[i.uid].full = true;
    }
    // too many cards for this screen: once more with every card at its smallest
    if (rest.some(i => out[i.uid].full) && items.some(i => i.smaller?.length)) {
        const least = items.map(i => { const s = i.smaller?.[i.smaller.length - 1]; return s ? { uid: i.uid, x: i.x, y: i.y, w: s.w, h: s.h } : i; });
        const tight = layout(least, fixed, f), count = l => items.filter(i => l[i.uid].full).length;
        if (count(tight) < count(out)) {
            for (const i of items) if (i.smaller?.length) tight[i.uid].size = i.smaller[i.smaller.length - 1].size;
            return tight;
        }
    }
    return out;
}

// The size whose corner is nearest to where the corner was dragged. sizes: [{ size, w, h }]
function sizeAt(w, h, sizes, last) {
    let best = null, dist = Infinity;
    for (const s of sizes) {
        const d = Math.hypot(s.w - w, s.h - h) - (s.size === last ? 12 : 0);
        if (d < dist) { dist = d; best = s; }
    }
    return best;
}

// The clock is not a grid card. It stays where it is dropped, but sticks to margins, the middle
// of the screen and card edges within 10 px (Rainmeter `Skin::SnapToWindow`: distance and edges only, own code),
// and never lies on a card, the bar or the Dock.
function magnet(r, others, f) {
    const pull = (v, len, lines, lo, hi) => {
        let best = Math.round(v), d = 10.01;
        for (const l of lines) if (Math.abs(l - v) < d) { d = Math.abs(l - v); best = l; }
        return Math.round(clamp(best, lo, Math.max(lo, hi)));
    };
    const xs = [f.ox, f.W - f.right - (f.ox - f.left) - r.w, (f.W - r.w) / 2], ys = [f.top, f.H - f.bottom - r.h, (f.H - r.h) / 2];
    for (const o of others) {
        if (r.y < o.y + o.h + 3 * GAP && o.y < r.y + r.h + 3 * GAP) xs.push(o.x + o.w + GAP, o.x - GAP - r.w);
        if (r.x < o.x + o.w + 3 * GAP && o.x < r.x + r.w + 3 * GAP) ys.push(o.y + o.h + GAP, o.y - GAP - r.h);
        xs.push(o.x, o.x + o.w - r.w); ys.push(o.y, o.y + o.h - r.h);
    }
    const x0 = f.left + SIDE, x1 = f.W - f.right - SIDE - r.w, y1 = f.H - f.bottom - r.h;
    const p = { x: pull(r.x, r.w, xs, x0, x1), y: pull(r.y, r.h, ys, f.top, y1), w: r.w, h: r.h };
    if (free(p, others)) return p;
    let best = null, dist = Infinity; // on a card: the nearest free spot
    for (let x = x0; x <= x1; x += 16) for (let y = f.top; y <= y1; y += 16) {
        const q = { x: x, y: y, w: r.w, h: r.h }, d = (x - r.x) * (x - r.x) + (y - r.y) * (y - r.y);
        if (d < dist && free(q, others)) { dist = d; best = q; }
    }
    return best;
}
