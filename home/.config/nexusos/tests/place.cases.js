// Cases for place.js. run(P) returns { passed, failed: [text] }. Run by tst_place.qml, in the engine that runs place.js.
function run(P) {
    const out = { passed: 0, failed: [] };
    const ok = (name, v) => { if (v) out.passed++; else out.failed.push(name); };
    const full = P.frame(1920, 1080, 56, 101), small = P.frame(1536, 864, 56, 101), tiny = P.frame(1024, 768, 56, 101);
    const box = { s: [160, 160], m: [336, 160], l: [336, 336] };
    const it = (uid, z, c, r, f) => ({ uid: uid, x: Math.round((f ?? full).ox + 88 * c), y: 56 + 88 * r, w: box[z][0], h: box[z][1] });
    const inside = (r, f) => r.x >= 16 && r.y >= f.top && r.x + r.w <= f.W - 16 && r.y + r.h <= f.H - f.bottom;
    const clean = (l, f) => l.every((a, i) => inside(a, f) && l.every((b, j) => i === j || !P.hits(a, b)));
    const apply = (l, m) => l.map(o => Object.assign({}, o, m[o.uid] ?? {}));

    // grid and edges
    ok("margins equal left and right", (() => { const f = full, n = P.spots(160, 160, f), r = P.at(n.cols, 0, 160, 160, f); return f.ox === f.W - (r.x + r.w); })());
    for (const [x, y] of [[-900, -900], [9999, -900], [-900, 9999], [9999, 9999], [0, 1000], [960, 20]])
        for (const z of ["s", "m", "l"]) ok(`edge ${x},${y} ${z}`, inside(P.snap({ x: x, y: y, w: box[z][0], h: box[z][1] }, full), full));
    const a0 = it("a", "s", 4, 2);
    ok("on the grid stays", P.same(P.snap(a0, full), { x: a0.x, y: a0.y, w: 160, h: 160 }));
    ok("44 px steps over", P.snap({ x: a0.x + 45, y: a0.y, w: 160, h: 160 }, full).x === a0.x + 88);
    ok("sticks to the shown place", P.snap({ x: a0.x + 50, y: a0.y, w: 160, h: 160 }, full, P.snap(a0, full)).x === a0.x);
    ok("lets go 12 px past the middle", P.snap({ x: a0.x + 57, y: a0.y, w: 160, h: 160 }, full, P.snap(a0, full)).x === a0.x + 88);

    // before the pause: nobody moves
    const b0 = it("b", "s", 8, 2);
    let d = P.drop({ x: b0.x + 5, y: b0.y - 5, w: 160, h: 160 }, [b0], [], full, false, a0);
    ok("no push: nobody moves", Object.keys(d.moved).length === 0 && !P.hits(d.to, b0));
    // after it
    d = P.drop({ x: b0.x + 5, y: b0.y - 5, w: 160, h: 160 }, [b0], [], full, true, a0);
    ok("same size swaps", d.to.x === b0.x && d.to.y === b0.y && d.moved.b.x === a0.x && d.moved.b.y === a0.y);
    d = P.drop({ x: b0.x + 88, y: b0.y, w: 160, h: 160 }, [b0], [], full, true, a0);
    ok("half covered: moves next to it, no swap", d.moved.b && d.moved.b.x === b0.x - 88 && d.moved.b.y === b0.y);
    const far = it("z", "s", 16, 6);
    d = P.drop(b0, [b0, far], [], full, true, a0);
    ok("only the covered one moves", d.moved.b && !d.moved.z);
    // the clock never moves
    const clock = { x: 80, y: 72, w: 230, h: 230 };
    d = P.drop({ x: 90, y: 90, w: 160, h: 160 }, [], [clock], full, true, a0);
    ok("clock is not covered", !P.hits(d.to, clock) && inside(d.to, full));

    // push chains: 200 random layouts stay clean; the answer depends only on the start
    let seed = 7;
    const rnd = n => { seed = (seed * 1103515245 + 12345) % 2147483648; return Math.floor(seed / 2147483648 * n); };
    const dirty = [], moody = [];
    for (let t = 0; t < 200; t++) {
        const f = [full, small, tiny][t % 3], l = [];
        for (let i = 0; i < 9; i++) {
            const z = ["s", "m", "s"][rnd(3)], p = P.nearest({ x: rnd(f.W), y: rnd(f.H), w: box[z][0], h: box[z][1] }, l, f);
            if (p) l.push(Object.assign({ uid: "w" + i }, p));
        }
        const me = l[0], rest = l.slice(1), want = { x: rnd(f.W), y: rnd(f.H), w: me.w, h: me.h };
        const r1 = P.drop(want, rest, [], f, true, me), before = JSON.stringify(rest);
        if (!r1 || !clean(apply(rest, r1.moved).concat([r1.to]), f)) dirty.push(t);
        P.drop({ x: rnd(f.W), y: rnd(f.H), w: me.w, h: me.h }, rest, [], f, true, me);
        if (!(JSON.stringify(P.drop(want, rest, [], f, true, me)) === JSON.stringify(r1) && JSON.stringify(rest) === before)) moody.push(t);
    }
    ok("random layouts stay clean, not: " + dirty, dirty.length === 0); ok("random layouts are repeatable, not: " + moody, moody.length === 0);

    // chain that does not fit: a screen full of small cards, a large one has no place
    const packed = [];
    for (let y = 56; y + 160 <= 768 - 101; y += 176) for (let x = Math.round(tiny.ox); x + 160 <= 1008; x += 176) packed.push({ uid: `p${x}-${y}`, x: x, y: y, w: 160, h: 160 });
    ok("full screen: refused", P.drop({ x: 300, y: 300, w: 336, h: 336 }, packed, [], tiny, true) === null);
    d = P.drop({ x: packed[7].x, y: packed[7].y, w: 160, h: 160 }, packed.slice(1), [], tiny, true, packed[0]);
    ok("full screen: swap still works", d && d.moved[packed[7].uid].x === packed[0].x && d.moved[packed[7].uid].y === packed[0].y);
    ok("wider than the screen: refused", P.drop({ x: 0, y: 0, w: 1200, h: 160 }, [], [], tiny, true) === null);

    // another screen or scale
    const l20 = [];
    for (let i = 0; i < 20; i++) { const z = i % 7 === 0 ? "m" : "s", p = P.nearest({ x: (i * 397) % 1700, y: 56 + (i * 211) % 700, w: box[z][0], h: box[z][1] }, l20, full); l20.push(Object.assign({ uid: "n" + i, smaller: z === "m" ? [{ size: "s", w: 160, h: 160 }] : [] }, p)); }
    const keep = P.layout(l20, [], full);
    ok("20 widgets: same screen, nothing moves", l20.every(i => keep[i.uid].x === i.x && keep[i.uid].y === i.y));
    for (const f of [small, tiny]) {
        const got = P.layout(l20.map(i => Object.assign({}, i, P.carry(i, 1920, 1080, f))), [], f);
        const r = l20.map(i => ({ x: got[i.uid].x, y: got[i.uid].y, w: got[i.uid].size === "s" ? 160 : i.w, h: i.h, full: got[i.uid].full }));
        if (f === small) ok("20 widgets at 1536x864: clean", clean(r, f) && !r.some(q => q.full));
        else ok("20 widgets at 1024x768: those with a place are clean", clean(r.filter(q => !q.full), f));
    }
    const m12 = [];
    for (let i = 0; i < 20; i++) m12.push({ uid: "q" + i, x: (i * 397) % 1700, y: 56 + (i * 211) % 700, w: 336, h: 160, smaller: [{ size: "s", w: 160, h: 160 }] });
    const t12 = P.layout(m12, [clock], small), r12 = m12.map(i => ({ x: t12[i.uid].x, y: t12[i.uid].y, w: t12[i.uid].size === "s" ? 160 : 336, h: 160 }));
    ok("20 medium cards and the clock at 1536x864: all have a place", clean(r12, small) && !m12.some(i => t12[i.uid].full));
    const br = P.layout([Object.assign(it("c", "s", 0, 0), P.carry({ x: 1716, y: 760, w: 160, h: 160 }, 1920, 1080, small))], [], small).c;
    ok("bottom right stays bottom right", br.x > 768 && br.y > 432);
    ok("a free card keeps its place when another must move", (() => {
        const g = P.layout([it("x", "s", 0, 0), it("y", "s", 0, 0), it("w", "s", 2, 0)], [], full);
        return g.w.x === it("w", "s", 2, 0).x && g.w.y === 56 && g.x.y === 56 && g.x.x === it("x", "s", 0, 0).x;
    })());

    // sizes
    const zs = [{ size: "s", w: 160, h: 160 }, { size: "m", w: 336, h: 160 }, { size: "l", w: 336, h: 336 }];
    ok("corner to the right: medium", P.sizeAt(300, 170, zs, "s").size === "m");
    ok("corner right and down: large", P.sizeAt(330, 300, zs, "m").size === "l");
    ok("corner back: small", P.sizeAt(150, 150, zs, "l").size === "s");

    // the clock
    const c = (x, y, o) => P.magnet({ x: x, y: y, w: 230, h: 230 }, o ?? [], full);
    ok("clock keeps 80,72", c(80, 72).x === 80 && c(80, 72).y === 72);
    ok("clock: a free place is kept to the pixel", c(403, 307).x === 403 && c(403, 307).y === 307);
    ok("clock: not under the bar", c(400, 0).y === 56);
    ok("clock: not under the Dock", c(400, 1000).y + 230 === 1080 - 101);
    ok("clock: sticks to the middle", c(838, 300).x === 845);
    ok("clock: sticks to a card edge", c(b0.x + 7, b0.y + 180, [b0]).x === b0.x && c(b0.x + 7, b0.y + 180, [b0]).y === b0.y + 176);
    ok("clock: never on a card", !P.hits(c(b0.x + 20, b0.y + 20, [b0]), b0));

    // under windows
    const w0 = { x: 1500, y: 60, w: 336, h: 160 };
    ok("no window: in view", P.inView(w0, []));
    ok("a small window elsewhere: in view", P.inView(w0, [{ x: 100, y: 500, w: 600, h: 400 }]));
    ok("a window over a third of it: in view", P.inView(w0, [{ x: 1400, y: 40, w: 212, h: 400 }]));
    ok("a window over all of it: not in view", !P.inView(w0, [{ x: 1000, y: 40, w: 900, h: 900 }]));
    ok("two windows side by side with a gap over it: not in view", !P.inView(w0, [{ x: 8, y: 40, w: 1640, h: 900 }, { x: 1660, y: 40, w: 252, h: 900 }]));
    return out;
}
