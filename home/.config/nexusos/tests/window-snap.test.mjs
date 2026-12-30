// node window-snap.test.mjs [quickshell folder] : which zones Snap Assist still offers
import { read, load, eq, end } from "./lib.mjs";
import { spawnSync } from "node:child_process";

// ---- Snap Assist (mission/snap/free.js)
const { free } = load("mission/snap/free.js", "free");
const F = { left: [0, 0, .5, 1], right: [.5, 0, .5, 1], tl: [0, 0, .5, .5], tr: [.5, 0, .5, .5], bl: [0, .5, .5, .5], br: [.5, .5, .5, .5] };
const rest = { left: ["right"], right: ["left"], tl: ["tr", "bl", "br"], tr: ["tl", "bl", "br"], bl: ["tl", "tr", "br"], br: ["tl", "tr", "bl"] };
for (const [mx, my, W, H, barH, name] of [[0, 45, 1920, 1030, 37, "1920x1080"], [0, 45, 1366, 718, 37, "1366x768"], [1920, 45, 1536, 814, 0, "second screen, own header"], [-1080, 45, 1080, 1870, 37, "upright, left of the first"]]) {
    const g = 4, A = { x: mx + 5, y: my, w: W - 10, h: H };
    const rect = f => { const x0 = A.x + f[0] * (A.w + 2 * g), x1 = A.x + (f[0] + f[2]) * (A.w + 2 * g) - 2 * g, y0 = A.y + f[1] * (A.h + 2 * g), y1 = A.y + (f[1] + f[3]) * (A.h + 2 * g) - 2 * g;
        return { x: Math.round(x0), y: Math.round(y0), w: Math.round(x1) - Math.round(x0), h: Math.round(y1) - Math.round(y0) }; };
    const inZone = (id, z, grow = 0) => { const r = rect(F[z] ?? z); return { id, x: r.x + 1, y: r.y + barH, w: r.w - 2 + grow, h: r.h - barH - 1 }; };
    const loose = id => ({ id, x: mx + W * .2, y: my + H * .2, w: W * .5, h: H * .5 });
    const ask = (z, wins) => { const r = free(F[z], rest[z].map(k => F[k]), wins, rect); return [r.zones.map(x => Object.keys(F).find(k => F[k].every((v, i) => Math.abs(v - x[i]) < .001)) ?? x), r.wins]; };
    eq(name + ": no other window", ask("right", []), [["left"], []]);
    eq(name + ": left taken, second to the right: nothing to offer", ask("right", [inZone("a", "left")]), [[], []]);
    eq(name + ": the same mirrored", ask("left", [inZone("a", "right")]), [[], []]);
    eq(name + ": left taken and a loose one", ask("right", [inZone("a", "left"), loose("b")]), [[], ["b"]]);
    eq(name + ": left free, one loose", ask("right", [loose("b")]), [["left"], ["b"]]);
    eq(name + ": dropped on the taken half: the old one may go to the other", ask("left", [inZone("a", "left")]), [["right"], ["a"]]);
    eq(name + ": left taken, second to the upper right", ask("tr", [inZone("a", "left"), loose("b")]), [["br"], ["b"]]);
    eq(name + ": upper left taken, second to the right", ask("right", [inZone("a", "tl"), loose("b")]), [["bl"], ["b"]]);
    eq(name + ": three quarters taken", ask("tr", [inZone("a", "tl"), inZone("b", "bl"), inZone("c", "br")]), [[], []]);
    eq(name + ": an app that is wider than its half", ask("right", [inZone("a", "left", W * .05)]), [[], []]);
    eq(name + ": a window over the whole screen takes no zone", ask("right", [{ id: "a", x: A.x, y: A.y + barH, w: A.w, h: A.h - barH }]), [["left"], ["a"]]);
    eq(name + ": ten loose ones", ask("right", [..."abcdefghij"].map(loose)), [["left"], [..."abcdefghij"]]);
    eq(name + ": ten loose ones, left taken", ask("right", [..."abcdefghij"].map(loose).concat(inZone("z", "left"))), [[], [..."abcdefghij"]]);
}

// ---- a dropped window keeps its title bar in reach (mission/snap/reach.js)
const { reach } = load("mission/snap/reach.js", "reach");
for (const [X, Y, W, H, name] of [[0, 40, 1920, 1040, "1920x1080"], [0, 40, 1366, 728, "1366x768"], [-1080, 40, 1080, 1880, "upright, left of the first"]]) {
    const A = { x: X, y: Y, w: W, h: H }, at = (x, y, bar = 48, w = 600, h = 400) => reach({ x: X + x, y: Y + y, w, h }, bar, [A]), to = p => p && [p.x - X, p.y - Y];
    eq(name + ": in the open", at(200, 200), null);
    eq(name + ": title bar just below the top bar", at(200, 48), null);
    eq(name + ": one pixel behind it", to(at(200, 47)), [200, 48]);
    eq(name + ": dropped on the top bar", to(at(200, 10)), [200, 48]);
    eq(name + ": far above the screen", to(at(200, -390)), [200, 48]);
    eq(name + ": own header, behind the top bar", to(at(200, -20, 0)), [200, 0]);
    eq(name + ": below the lower edge", to(at(200, H + 30)), [200, H]);
    eq(name + ": title bar on the lower edge", at(200, H), null);
    eq(name + ": own header at the lower edge", to(at(200, H - 10, 0)), [200, H - 40]);
    eq(name + ": out to the left, 20 px left", to(at(-580, 200)), [-525, 200]);
    eq(name + ": half out to the left stays", at(-300, 200), null);
    eq(name + ": out to the right", to(at(W - 20, 200)), [W - 75, 200]);
    eq(name + ": a corner", to(at(W - 5, -30)), [W - 75, 48]);
    eq(name + ": higher than the screen: the top counts", to(at(0, 20, 48, W, H + 300)), [0, 48]);
    eq(name + ": a small one", to(at(-190, 200, 48, 200, 100)), [-150, 200]);
}
const one = { x: 0, y: 40, w: 1920, h: 1040 }, two = { x: 1920, y: 40, w: 1536, h: 824 };
eq("between two screens: seen on the other", reach({ x: 1900, y: 200, w: 600, h: 400 }, 48, [one, two]), null);
eq("two screens, behind both bars: on the one of the drop", reach({ x: 1900, y: 20, w: 600, h: 400 }, 48, [two, one]), { x: 1900, y: 88 });
eq("no screen known", reach({ x: 0, y: 0, w: 9, h: 9 }, 48, []), null);

// ---- functions of a QML file, run on their own
const qml = (f, names) => { const t = read(f); return names.map(n => { const at = t.indexOf(`function ${n}(`); let i = t.indexOf("{", at), d = 0; if (at < 0) return ""; do { d += t[i] === "{" ? 1 : t[i] === "}" ? -1 : 0; i++; } while (d); return t.slice(at, i); }).join("\n"); };
// ---- SUPER+arrows (mission/snap/SnapOverlay.qml)
function overlay() {
    const t = read("mission/snap/SnapOverlay.qml"), prop = n => t.match(new RegExp(`readonly property var ${n}: \\((\\{[\\s\\S]*?\\})\\)`))[1];
    const S = { snapped: {}, saved: {}, mode: "", assistWins: [], assistZones: [], assistSel: 0, gapsIn: 4, out: [], edgeFrac: null, keyMap: null, Hyprland: { dispatch: l => S.out.push(l) },
        workArea: () => ({ x: 5, y: 45, w: 1910, h: 1030 }), monAt: () => S.screen, screen: {}, clients: [], titleBar: 48, maxArea: () => S.free, free: { x: 0, y: 40, w: 1920, h: 1040 }, tellSnapped() {}, endAssist() {}, closePick() {}, focusStill() {}, usualBox: () => ({}), fetchThen: f => f() };
    S.edgeFrac = new Function("return " + prop("edgeFrac"))(); S.keyMap = new Function("return " + prop("keyMap"))();
    new Function("S", `with (S) { ${qml("mission/snap/SnapOverlay.qml", ["fracRect", "zoneKey", "keep", "oldBox", "smallLua", "tiled", "snapTo", "restore", "onKey", "assistPick"])}; S.onKey = onKey; S.snapTo = snapTo; S.assistPick = assistPick; }`)(S);
    S.press = (dir, fs) => { S.out = []; S.onKey(dir, ["", "0xa", ...(S.box ?? [100, 100, 600, 400]), fs ? 1 : 0]); return S.snapped["0xa"]?.key ?? (S.out.join().includes("minimize(") ? "minimized" : "free"); };
    return S;
}
for (const [dir, want] of [["up", "tr"], ["left", "free"], ["down", "br"], ["right", "right"]]) {
    const S = overlay();
    S.assistWins = [{ address: "0xa", at: [1, 2], size: [3, 4] }]; S.assistZones = [{ frac: [.5, 0, .5, 1], rect: {} }];
    S.assistPick(S.assistWins[0]);
    eq(`right half through Snap Assist, then ${dir}`, S.press(dir), want);
}
{ const S = overlay(); S.snapTo("0xa", "left", S.edgeFrac.left, -1, false, {}); S.press("down", true);
  eq("left half, maximised, put back: still the left half", S.snapped["0xa"]?.key, "left"); eq("and down once more: the lower quarter", S.press("down"), "bl"); }
{ const S = overlay(); S.press("left"); eq("left half, moved out of it, left again: back into it", (S.press("left"), S.out.join().includes("place(")), true); }
{ const S = overlay(); S.clients = [{ address: "0xa", floating: false }]; eq("a tile does not count as snapped", S.press("left"), "free"); eq("and nothing is placed", S.out.join().includes("place("), false); }
for (const [free, want] of [[{ x: 0, y: 40, w: 1920, h: 1040 }, "1200, 300, 700, 600"], [{ x: 0, y: 40, w: 1280, h: 680 }, "580, 120, 700, 600"], [{ x: 1920, y: 40, w: 1920, h: 1040 }, "3120, 300, 700, 600"]]) {
    const S = overlay(); S.box = [1200, 300, 700, 600]; S.press("left"); S.free = free; S.press("right");
    eq(`put back on ${free.w}x${free.h} at ${free.x}`, S.out.join().match(/place\("0xa", ([^)]*), true\)/)?.[1], want);
}

// ---- Mission: an empty desktop that is kept, dragged onto another one (needs lua)
const lua = ["lua", "luajit"].find(l => !spawnSync(l, ["-v"]).error);
if (lua) {
    const swap = (rules, wins, full) => {
        const S = { allClients: wins.map(([address, id]) => ({ address, workspace: { id }, fullscreen: full ? 1 : 0 })), activeWs: 1, wsMon: { 1: "eDP-1", 2: "eDP-1", 3: "eDP-1" }, mon: { name: "eDP-1" }, pulseTimer: { restart() {} }, refetch: { restart() {} }, hyprLua: l => S.lua = l };
        new Function("S", `with (S) { ${qml("mission/shell.qml", ["swapDesktops"])}; swapDesktops(3, 1); }`)(S);
        const src = `local rules, wins, at = {}, { ${wins.map(([a, id]) => `["${a}"] = ${id}`).join(", ")} }, 1
hl = { dsp = { focus = function(o) return function() at = o.workspace end end, window = { move = function(o) return function() ${full ? 'for _, i in pairs(wins) do if i == o.workspace then print("two at once") end end; ' : ""}wins[o.window:sub(9)] = o.workspace end end } }, dispatch = function(f) f() end,
  workspace_rule = function(o) local r = { id = tonumber(o.workspace), on = true }; function r:set_enabled(v) self.on = v end; rules[#rules + 1] = r; return r end }
MC_RULES = {}; for _, i in ipairs({ ${rules.join(", ")} }) do MC_RULES[i] = hl.workspace_rule({ workspace = tostring(i) }) end
${S.lua}
local there = { [at] = true }; for _, i in pairs(wins) do there[i] = true end; for _, r in ipairs(rules) do if r.on then there[r.id] = true end end
local out = {}; for i = 1, 3 do if there[i] then out[#out + 1] = i end end; print(table.concat(out, ","))`;
        const r = spawnSync(lua, ["-"], { input: src, encoding: "utf8" }); return r.stdout.trim() || r.stderr;
    };
    eq("empty desktop 3 dragged onto 1: three desktops stay", swap([3], [["a", 1], ["b", 2]]), "1,2,3");
    eq("both kept", swap([1, 3], [["a", 1], ["b", 2]]), "1,2,3");
    eq("a maximised window on both: never on the same desktop", swap([], [["a", 1], ["b", 2], ["c", 3]], true), "1,2,3");
    eq("windows on both", swap([], [["a", 1], ["b", 2], ["c", 3]]), "1,2,3");
}

end(lua ? "" : " (lua is not installed: the desktop swap is left out)");
