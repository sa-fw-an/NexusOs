.pragma library
// Who gives way when the bar gets full. Idea and shape from DankMaterialShell, Modules/DBar/OverflowLayout.js @ 9d24443 (MIT):
// measure what everything would need, take things away in a fixed order until it fits, and let them come back only when they
// fit with some room to spare. The middle stays in the middle as long as it can, as in GNOME Shell js/ui/panel.js.
// Only numbers in, only numbers out: the bars (BarContent.qml, VerticalBarContent.qml) say what each level needs.

// bar: { length, slack,
//   start, end: what the part before / after the workspaces needs at each level, all there first, least last,
//   soft: levels of `end` that go before the workspaces leave the middle, centred: is there a middle to keep,
//   cells, cell, pad: the workspaces, least: so many stay until nothing else is left to give }
// -> { start, end: the levels, cells, fits }
function fit(bar, length) {
    const start = falling(bar.start), end = falling(bar.end);
    const middle = c => c * bar.cell + bar.pad;
    const least = Math.min(bar.least, bar.cells);
    let s = 0, e = 0, c = bar.cells;
    if (bar.centred) {
        const half = (length - middle(c)) / 2;
        while (e < bar.soft && end[e] > half) e++;
        while (s < start.length - 1 && start[s] > half) s++;
    }
    const over = () => start[s] + middle(c) + end[e] > length;
    while (over()) {
        if (s < start.length - 1 && (e >= bar.soft || start[s] >= end[e])) s++;
        else if (e < bar.soft) e++;
        else if (c > least) c--;
        else if (e < end.length - 1) e++;
        else if (c > 1) c--;
        else break;
    }
    return { start: s, end: e, cells: c, fits: !over() };
}

// a level never needs more than the one before it (an arrow can be wider than the one icon it would hide)
function falling(list) {
    let least = Infinity;
    return list.map(n => least = Math.min(least, n));
}

// `was` = the plan in use, null at the start
function plan(bar, was) {
    const now = fit(bar, bar.length);
    if (!was) return now;
    const spare = fit(bar, bar.length - 2 * bar.slack);
    const level = (n, s, w) => n >= w ? n : Math.min(w, s); // more to hide: at once; less: only with room to spare
    return { start: level(now.start, spare.start, was.start), end: level(now.end, spare.end, was.end),
        cells: now.cells <= was.cells ? now.cells : Math.max(was.cells, spare.cells), fits: now.fits };
}

function same(a, b) { return !!a && !!b && a.start === b.start && a.end === b.end && a.cells === b.cells; }

// where the workspaces begin: the middle, or as near to it as the two sides allow
function place(length, size, start, end) { return Math.max(start, Math.min((length - size) / 2, length - end - size)); }
