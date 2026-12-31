// node mix.test.mjs [quickshell folder] : a desktop put together from several setups (services/setups/Mix.js), with the real setups
import { readFileSync, existsSync } from "node:fs";
import { join } from "node:path";
import { load, eq, ok, end } from "./lib.mjs";
const Q = process.argv[2] ?? new URL("../../quickshell", import.meta.url).pathname, dir = join(Q, "nexus/setups");
const M = load("nexus/services/setups/Mix.js", "PLACES, choices, of, whole, changed, framed, norm, names");
const list = JSON.parse(readFileSync(join(dir, "list.json"))).filter(id => existsSync(join(dir, id, "setup.json"))).map(id => ({ ...JSON.parse(readFileSync(join(dir, id, "setup.json"))), id }));
const base = "nexusos", here = f => existsSync(join(dir, base, f)), plain = Object.fromEntries(M.PLACES.map(p => [p, base]));

ok("there are setups to mix", list.length >= 8);
eq("the paths come out short", [M.norm("../hud/../fluid/Frame.qml"), M.norm("../a/b/../c.qml")], ["../fluid/Frame.qml", "../a/c.qml"]);
eq("HUD's bar is Fluid's: offered under that name", M.choices("bar", list).filter(i => ["fluid", "hud"].includes(i)), ["fluid"]);
eq("a bar that draws the Dashboard is no choice for the Dashboard", M.choices("dashboard", list).filter(i => M.framed(list.find(s => s.id === i))), []);
eq("nothing chosen is the standard desktop", [M.whole(plain, list).parts, M.whole(plain, list).lock], [{}, ""]);
// a setup taken apart and put together again is the same setup
for (const s of list) {
    const w = M.whole(M.of(s, list, base), list), full = f => M.norm(`../${s.id}/${f}`);
    eq(`${s.id}: the same parts again`, Object.entries(w.parts).sort(), Object.entries(s.parts ?? {}).map(([k, f]) => [k, full(f)]).sort());
    eq(`${s.id}: the same lock screen, bar places and widgets`, [w.lock, w.barPlaces, Object.keys(w.faces), w.widgetTypes, w.glass], [full(s.lock), s.barPlaces, Object.keys(s.faces ?? {}), s.widgetTypes ?? [], s.glass === true]);
}
// every bar with every Dashboard, Dock and desktop: all files are there, and never two of anything
const all = p => [base, ...M.choices(p, list)], bad = [];
let n = 0;
for (const bar of all("bar")) for (const dashboard of all("dashboard")) for (const dock of all("dock")) for (const desktop of all("desktop")) {
    const w = M.whole({ ...plain, bar, dashboard, dock, desktop }, list), b = list.find(s => s.id === bar); n++;
    for (const f of [...Object.values(w.parts), ...Object.values(w.faces).map(x => x.file)]) if (!here(f)) bad.push(`${bar} ${dashboard} ${dock} ${desktop}: ${f} is not there`);
    if (M.framed(b) && w.parts.dashboard !== w.parts.osd) bad.push(`${bar} with the Dashboard of ${dashboard}: two of them`);
    if (!M.framed(b) && !!w.parts.dashboard !== (dashboard !== base)) bad.push(`${bar} with the Dashboard of ${dashboard}: not the chosen one`);
    if (!!w.parts.dock !== (dock !== base)) bad.push(`${bar} brings a Dock that was not chosen`);
}
eq(`${n} mixes`, bad, []);
{
    const a = M.whole({ ...plain, bar: "terminal", dock: "terminal" }, list);
    eq("another Dock leaves the bar alone", M.changed(a, M.whole({ ...plain, bar: "terminal", dock: "night-glass" }, list)), ["dock"]);
    eq("a frame goes with its bar", M.changed(M.whole({ ...plain, bar: "glass-island" }, list), M.whole(plain, list)).sort(), ["bar", "frame"]);
}
eq("a setup that is gone is the standard one", M.whole({ ...plain, bar: "gone", lock: "gone" }, list).parts, {});
eq("an own setup starts as the one it was made from", M.of({ own: true, base: "terminal" }, list, base).dock, "terminal");
eq("the places are the same for saving", JSON.parse(readFileSync(join(Q, "nexus/scripts/setups/looks.py"), "utf8").match(/^PLACES = \((.*?)\)/m)[1].replace(/^/, "[") + "]"), M.PLACES);
end();
