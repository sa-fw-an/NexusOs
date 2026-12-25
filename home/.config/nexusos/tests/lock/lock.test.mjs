// node lock.test.mjs [path to lockLogic.js]: who may unlock, as a table.
import { readFileSync } from "node:fs";
import vm from "node:vm";
import { homedir } from "node:os";
const file = process.argv[2] ?? `${homedir()}/.config/quickshell/nexus/modules/common/panels/lock/logic/lockLogic.js`;
const L = vm.createContext({ Math, Number });
vm.runInContext(readFileSync(file, "utf8").replace(/^\.pragma library.*$/m, ""), L);
let bad = 0, n = 0;
const is = (name, got, want) => { n++; if (JSON.stringify(got) !== JSON.stringify(want)) { bad++; console.log("FAIL", name, got, want); } };
// ticket, epoch, locked, unlocking: every combination; exactly one kind may open
for (const t of [undefined, null, NaN, "2", 0, 1, 2, 3]) for (const e of [0, 1, 2, 3]) for (const l of [true, false, undefined, 1]) for (const u of [true, false, undefined])
    is(`grant ${t} ${e} ${l} ${u}`, L.mayGrant(t, e, l, u), typeof t === "number" && t > 0 && t === e && l === true && u !== true);
const on = { locked: true, enabled: true, awake: true, unlocking: false, active: false, succeeded: false, failures: 0, max: 5 };
is("listen", L.mayListen(on), true);
for (const k of [{ locked: false }, { enabled: false }, { awake: false }, { unlocking: true }, { active: true }, { succeeded: true }, { failures: 5 }, { failures: 6 }, { failures: NaN }])
    is(`listen ${JSON.stringify(k)}`, L.mayListen({ ...on, ...k }), false);
const c = (o) => { const r = L.classify({ noMatch: false, took: 1000, timeoutMs: 600000, streak: 0, ...o }); return [r.reason, r.counts, r.streak, r.retryMs]; };
is("no match", c({ noMatch: true, streak: 3 }), ["no-match", true, 0, 400]);
is("timeout", c({ took: 600100 }), ["timeout", false, 0, 500]);
is("error", c({}), ["error", false, 1, 2000]); is("error 5", c({ streak: 9 }), ["error", false, 10, 30000]);
const e = (...a) => { const r = L.enrolled(...a); return [r.enrolled, r.sure]; };
is("list yes", e(0, "Fingerprints for user a", false), [true, true]);
is("list none", e(0, "User a has no fingers enrolled for x.", true), [false, true]);
is("list failed, known", e(1, "", true), [true, false]); is("list failed, unknown", e(1, "", false), [false, false]);
is("list text but failed", e(1, "Fingerprints for user a", false), [false, false]);
is("lock", L.onLockRequest(false, false, false), "lock"); is("pending", L.onLockRequest(false, false, true), "ignore");
is("locked", L.onLockRequest(true, false, false), "ignore"); is("leaving", L.onLockRequest(true, true, false), "relock");
is("restore", [L.restoredFailures(true, 4, 5), L.restoredFailures(false, 4, 5), L.restoredFailures(true, 99, 5), L.restoredFailures(true, undefined, 5), L.restoredFailures(true, -1, 5)], [4, 0, 5, 5, 5]);
for (const [t, w] of [["open", "open"], ["open\n", "open"], ["standin", "standin"], ["standin-unsure\n", "standin-unsure"], ["standinx", "locked"], ["locked", "locked"], ["", "locked"], [undefined, "locked"], [null, "locked"], ["Open", "locked"], ["not open", "locked"]])
    is(`state ${t}`, L.sessionState(t), w);
for (const s of ["open", "locked", "standin", "standin-unsure", "", undefined]) for (const f of [true, false]) for (const o of [true, false, undefined]) for (const w of [true, false])
    is(`start ${s} ${f} ${o} ${w}`, L.atStart(s, f, o, w), String(s).startsWith("standin") ? "wait" : s !== "open" ? "relock" : f && (o === true || w) ? "lock" : "open");
console.log(`${n - bad} passed, ${bad} failed`); process.exit(bad ? 1 : 0);
