.pragma library
// Where a dropped window has to go so that its title bar can be taken hold of again: tests/window-snap.test.mjs.
// The rule is mutter's constrain_titlebar_visible (src/core/constraints.c, GPL-2.0-or-later): nothing of the title bar above
// the free area, all of it above the lower edge, and to the sides a quarter of the window, 10 to 75 px, stays on the screen.
// It looks at the end of a drag only, so a window can still be carried anywhere.

// box: the window's content { x, y, w, h }; bar: height of the title bar above it (0 = its own header, inside the box);
// areas: free area of every screen, that of the drop first -> { x, y }, null = it can stay
function reach(box, bar, areas) {
    const least = Math.max(10, Math.min(75, box.w / 4)), grip = bar || 40;
    const sees = a => box.y - bar >= a.y && box.y - bar + grip <= a.y + a.h && box.x + box.w - least >= a.x && box.x + least <= a.x + a.w;
    if (!areas.length || areas.some(sees)) return null;
    const a = areas[0], put = (v, low, high) => Math.max(low, Math.min(v, high));
    return { x: Math.round(put(box.x, a.x + least - box.w, a.x + a.w - least)), y: Math.round(put(box.y, a.y + bar, a.y + a.h - grip + bar)) };
}
