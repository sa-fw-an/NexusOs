// node loss.test.mjs : where the line is between a loss and a wish (store.js refill, shrunk)
import { readFileSync } from "node:fs"; import vm from "node:vm";
const src = readFileSync(process.env.STORE_JS ?? new URL("../../quickshell/nexus/modules/common/store/store.js", import.meta.url), "utf8").replace(/^\.pragma.*$/m, "");
const c = {}; vm.createContext(c); vm.runInContext(src + ";this.S={refill,shrunk,undone,merge,conflict,Section,sparse}", c); const { refill, shrunk, undone, merge, conflict, Section, sparse } = c.S;
let bad = 0; const ok = (n, v) => { if (!v) bad++; console.log(v ? "ok  " : "BAD ", n); };
const def = {}; for (let g = 0; g < 40; g++) { def["g" + g] = {}; for (let k = 0; k < (g === 0 ? 80 : 9); k++) def["g" + g]["k" + k] = k; }
const cp = o => JSON.parse(JSON.stringify(o)), J = JSON.stringify, mine = cp(def); mine.g3.k1 = 77; mine.g8.k2 = "x"; mine.g0.k5 = 5000; mine.g20.k1 = 9;
const r = (t, f = mine) => refill(typeof t === "string" ? t : J(t), J(f), def), cut = (n, step = 1) => { const o = cp(mine); Object.keys(o).filter((_, i) => i % step === 0).slice(0, n).forEach(k => delete o[k]); return o; };
const whole = x => x && c.S && J(JSON.parse(x.text), null) && Object.keys(mine).every(k => J(Object.entries(JSON.parse(x.text)[k]).sort()) === J(Object.entries(mine[k]).sort()));
ok("{} is a loss, all back", whole(r({}))); ok("every other group gone, all back", whole(r(cut(99, 2)))); ok("8 of 40 groups gone", whole(r(cut(8))));
{ const o = cp(mine); for (const k of Object.keys(o).slice(0, 20)) o[k] = 42; ok("groups turned into numbers", whole(r(o))); }
{ const o = cut(99, 2); o.g1.k3 = "edited"; const x = r(o); ok("what the file still has wins", x && JSON.parse(x.text).g1.k3 === "edited"); }
ok("one key removed by hand", r((() => { const o = cp(mine); delete o.g3.k1; return o; })()) === null);
ok("three groups removed by hand", r((() => { const o = cp(mine); for (const g of ["g3", "g8", "g20"]) delete o[g]; return o; })()) === null);
ok("three groups with the largest one among them", whole(r(cut(3))));
{ const o = cp(mine); delete o.g8; ok("one group removed", r(o) === null); } { const o = cp(mine); delete o.g0; ok("the largest group removed (19 %)", r(o) === null); }
{ const o = cp(mine); o.g0 = {}; ok("the largest group emptied", r(o) === null); }
ok("reset: every key at its default", r(def) === null); ok("everything as before", r(mine) === null);
{ const old = cp(mine); for (const g of ["g37", "g38", "g39"]) delete old[g]; ok("file of an older version, compared with its own good copy", r(old, old) === null); ok("file of an older version against a newer one (3 groups new)", r(old) === null); }
{ const n = cp(mine); n.new1 = { a: 1 }; n.new2 = { b: 2 }; ok("newer version with more keys", r(n) === null); ok("back to a version without them", r(mine, n) === null); }
ok("nothing had been changed: nothing to lose", refill("{}", J(def), def) === null); ok("no good copy (first start)", refill("{}", "", def) === null); ok("damaged text is not judged here", r("{") === null);
ok("flat file {}", refill("{}", '{"mode":3,"saveTo":"clipboard","timer":0,"sound":false}', { mode: 2, saveTo: "folder", timer: 0, sound: false }) !== null);
ok("one of four flat keys removed", refill('{"mode":3,"saveTo":"clipboard","timer":0}', '{"mode":3,"saveTo":"clipboard","timer":0,"sound":true}', { mode: 2, saveTo: "folder", timer: 0, sound: false }) === null);
ok("notes emptied", shrunk("a longer note of mine\nline 2", "", "text")); ok("notes: a word removed", !shrunk("a longer note of mine\nline 2", "a longer note of mine\nline", "text")); ok("tasks emptied", shrunk('[{"t":"a","d":false},{"t":"b","d":true}]', "[]", "array")); ok("one of four tasks removed", !shrunk('[1,2,3,4]', "[1,2,3]", "array"));
const u = (b, o, t, k = "object") => undone(typeof b === "string" ? b : J(b), typeof o === "string" ? o : J(o), typeof t === "string" ? t : J(t), k);
ok("put back over ours: seen", u({ d: { h: 1 }, t: 1 }, { d: { h: 2 }, t: 1 }, { d: { h: 1 }, t: 5 })); ok("theirs has ours too", !u({ h: 1, t: 1 }, { h: 2, t: 1 }, { h: 2, t: 5 }));
ok("the same key set to a third value is their wish", !u({ h: 1 }, { h: 2 }, { h: 3 })); ok("a list changed by both", u({ l: [1] }, { l: [1, 2] }, { l: [1, 3] })); ok("a new key of ours gone", u({ a: 1 }, { a: 1, b: 2 }, { a: 1, c: 1 }));
ok("notes", u("a", "a b", "a", "text")); ok("tasks", u([1], [1, 2], [1, 3], "array"));
// both changed the file at once
const sec = o => { const x = new Section(); for (const k in o) x[k] = o[k] && typeof o[k] === "object" && !Array.isArray(o[k]) ? sec(o[k]) : o[k]; return x; };
const m = (b, o, t, later) => J(JSON.parse(J(merge(b, sec(o), t, b, later))));
const B = { d: { h: 1, w: 1 }, t: 1 };
ok("different keys: both stay", [true, false].every(l => m(B, { d: { h: 2, w: 1 }, t: 1 }, { d: { h: 1, w: 3 }, t: 1 }, l) === J({ d: { h: 2, w: 3 }, t: 1 })) && !conflict(B, sec({ d: { h: 2, w: 1 }, t: 1 }), { d: { h: 1, w: 3 }, t: 1 }));
ok("the same key: the later one", m(B, { d: { h: 2, w: 1 }, t: 1 }, { d: { h: 3, w: 1 }, t: 1 }, true) === J({ d: { h: 3, w: 1 }, t: 1 }) && m(B, { d: { h: 2, w: 1 }, t: 1 }, { d: { h: 3, w: 1 }, t: 1 }, false) === J({ d: { h: 2, w: 1 }, t: 1 }) && conflict(B, sec({ d: { h: 2, w: 1 }, t: 1 }), { d: { h: 3, w: 1 }, t: 1 }));
ok("the same key, theirs later, our other key stays", m(B, { d: { h: 2, w: 1 }, t: 9 }, { d: { h: 3, w: 1 }, t: 1 }, true) === J({ d: { h: 3, w: 1 }, t: 9 }));
ok("both to the same value: no conflict", !conflict(B, sec({ d: { h: 2, w: 1 }, t: 1 }), { d: { h: 2, w: 1 }, t: 1 }));
ok("a third value at once: ours is kept, later it is their wish", undone(J({ h: 1 }), J({ h: 2 }), J({ h: 3 }), "object", true) && !undone(J({ h: 1 }), J({ h: 2 }), J({ h: 3 }), "object", false) && !undone(J({ h: 1, t: 1 }), J({ h: 2, t: 1 }), J({ h: 2, t: 5 }), "object", true));
// emptied, though valid: no use as a copy
const F = { a: { x: 1, y: 2 }, b: [1], c: { z: 1 }, d: 1 };
ok("emptied: {} and half", sparse("{}", F) && sparse(J({ a: F.a }), F) && sparse("{", F)); ok("whole, also with other values and unknown keys", !sparse(J({ a: { x: 9, y: 9 }, b: [], c: { z: 0 }, d: 5, e: 1 }), F));
console.log(bad ? bad + " BAD" : "all ok"); process.exit(bad ? 1 : 0);
