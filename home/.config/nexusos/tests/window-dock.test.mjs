// node window-dock.test.mjs [quickshell folder] : what a click on a Dock icon does, and when the Dock makes room
import { readFileSync } from "node:fs";
const Q = process.argv[2] ?? process.env.HOME + "/.config/quickshell";
const load = (f, names) => new Function(readFileSync(`${Q}/${f}`, "utf8").replace(/^\.pragma.*$/m, "") + `;return {${names}}`)();
let bad = 0, n = 0;
const eq = (what, got, want) => { n++; const g = JSON.stringify(got), w = JSON.stringify(want); if (g !== w) { bad++; console.log("FAIL", what, "\n  got ", g, "\n  want", w); } };

// ---- a click on a Dock icon (nexus/modules/ii/dock/pick.js)
const { pick } = load("nexus/modules/ii/dock/pick.js", "pick");
const w = (addr, hist, min = false, active = false) => ({ addr, hist, min, active });
eq("dock: no window", pick([]), "");
eq("dock: one, behind", pick([w("a", 3)]), "a");
eq("dock: one, in front: stays", pick([w("a", 0, false, true)]), "");
eq("dock: one, minimised", pick([w("a", 1, true)]), "a");
eq("dock: one in front, one minimised", pick([w("a", 0, false, true), w("b", 1, true)]), "b");
eq("dock: one behind, one minimised: the one on the screen first", pick([w("a", 4), w("b", 1, true)]), "a");
eq("dock: two minimised: the last one", pick([w("a", 5, true), w("b", 2, true)]), "b");
eq("dock: minimised, still marked active", pick([w("a", 5), w("b", 0, true, true)]), "a");
eq("dock: the only one is minimised and still marked active", pick([w("b", 0, true, true)]), "b");
eq("dock: two on the screen, in front: the other", pick([w("a", 0, false, true), w("b", 3), w("c", 1, true)]), "b");
eq("dock: three on the screen: round them all", pick([w("a", 0, false, true), w("b", 1), w("c", 2)]), "c");
eq("dock: one in front, three minimised: the last one", pick([w("a", 0, false, true), w("b", 9, true), w("c", 4, true), w("d", 7, true)]), "c");
// ---- when the Dock makes room (nexus/modules/ii/dock/room.js): every order in which events and answers can arrive
const room = load("nexus/modules/ii/dock/room.js", "asks, event, start, arrived, counts, parse, seen, covered");
// truth: what is so after each step (true = a window is over the Dock). Moves: the next step happens; its event arrives; Hyprland
// reads a question; an answer arrives. Wanted: at the end the Dock is right, and it never moved more often than the truth did
function orders(truth, sources, ruled) {
    let runs = 0, wrong = 0;
    const go = (at, heard, asks, pending, dock, moves) => {
        let any = false;
        const next = (...a) => { any = true; go(...a); };
        const ask = (as, pen, i) => { as = as.map(a => ({ ...a })); pen = pen.slice(); if (ruled ? room.event(as[i]) : !as[i].busy && (as[i].busy = true)) pen[i] = "asked"; return [as, pen]; };
        if (at < truth.length - 1) next(at + 1, heard, asks, pending, dock, moves);
        if (heard < at) { let as = asks, pen = pending; for (let i = 0; i < sources; i++) [as, pen] = ask(as, pen, i); next(at, heard + 1, as, pen, dock, moves); }
        for (let i = 0; i < sources; i++) {
            if (pending[i] === "asked") { const p = pending.slice(); p[i] = truth[at]; next(at, heard, asks, p, dock, moves); }
            else if (pending[i] !== null) {
                let as = asks.map(a => ({ ...a })), p = pending.slice(), d = dock; const v = p[i]; p[i] = null;
                if (ruled) { if (room.arrived(as[i])) d = v; else if (room.start(as[i])) p[i] = "asked"; } else { as[i].busy = false; d = v; }
                next(at, heard, as, p, d, moves + (d !== dock));
            }
        }
        if (!any) { runs++; const most = truth.slice(1).filter((t, i) => t !== truth[i]).length; if (dock !== truth.at(-1) || moves > most) wrong++; }
    };
    go(0, 0, Array.from({ length: sources }, room.asks), Array(sources).fill(null), truth[0], 0);
    return { runs, wrong };
}
for (const truth of [[false, true], [true, false], [false, false, true], [false, true, true], [true, true, false], [false, true, false], [true, false, true], [false, false, false, true]]) {
    const r = orders(truth, 1, true);
    eq(`dock room: ${truth}: every order (${r.runs})`, r.wrong, 0);
}
eq("control: two sources without the rule go wrong", orders([false, false, true], 2, false).wrong > 0, true);
eq("dock room: which events count", ["fullscreen", "workspacev2", "changefloatingmode", "closewindow", "movewindowv2", "activespecial", "configreloaded", "monitoradded", "windowtitle", "windowtitlev2", "activewindowv2", "openlayer", "screencast", "custom"].map(n => room.counts(n, "")), [true, true, true, true, true, true, true, true, false, false, false, false, false, false]);
eq("dock room: a carried window counts when it is let go", ["begin,1", "move,1,2", "end,1"].map(d => room.counts("snapdrag", d)), [false, false, true]);
eq("dock room: a broken answer is none", [room.parse(""), room.parse("[]"), room.parse("[]\n\n\n{"), room.parse("[]\n\n\n[]")], [null, null, null, null]);
const mon = [{ id: 0, name: "a", activeWorkspace: { id: 1 }, specialWorkspace: { name: "" } }, { id: 1, name: "b", activeWorkspace: { id: 5 }, specialWorkspace: { name: "special:x" } }];
const rw = (address, monitor, id, at = [0, 0], size = [100, 100], more = {}) => ({ address, monitor, at, size, workspace: { id, name: id < 0 ? "special:x" : String(id) }, fullscreen: 0, ...more });
const pl = { monitors: mon, clients: [rw("1", 0, 1), rw("2", 0, 2), rw("3", 1, 5), rw("4", 1, -9), rw("5", 0, 1, [0, 0], [9, 9], { hidden: true })] };
eq("dock room: windows of this screen's desktop", [room.seen(pl, "a"), room.seen(pl, "b"), room.seen(pl, "c"), room.seen(null, "a")].map(l => l.map(w => w.address)), [["1"], ["3", "4"], [], []]);
eq("dock room: a carried window counts where the hand has it", room.seen({ ...pl, held: { address: "1", at: [500, 700], size: [100, 100] } }, "a")[0].at, [500, 700]);
const box = { l: 400, r: 900, t: 690, b: 768 };
eq("dock room: over the Dock, beside it, above it, full screen", [rw("", 0, 1, [500, 600], [100, 100]), rw("", 0, 1, [0, 600], [400, 168]), rw("", 0, 1, [500, 100], [100, 590]), rw("", 0, 1, [0, 0], [1, 1], { fullscreen: 2 })].map(w => room.covered([w], box)), [true, false, false, true]);

console.log(bad ? `${bad} of ${n} failed` : `all ${n} passed`); process.exit(bad ? 1 : 0);
