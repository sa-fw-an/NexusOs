// What the *.test.mjs files share. Each takes the quickshell folder to test as its first argument (default: the one beside this folder).
import { readFileSync } from "node:fs";
import path from "node:path";
export const Q = process.argv[2] ?? path.join(import.meta.dirname, "../../quickshell");
export const read = f => readFileSync(`${Q}/${f}`, "utf8");
// the functions of a QML library, by name
export const load = (f, names) => new Function(read(f).replace(/^\.pragma.*$/m, "") + `\nreturn { ${names} }`)();
let n = 0, bad = 0;
export function eq(what, got, want) {
    const g = JSON.stringify(got), w = JSON.stringify(want); n++;
    if (g !== w) { bad++; console.log("FAIL", what, "\n  got ", g, "\n  want", w); }
}
export const ok = (what, v) => eq(what, !!v, true);
export function end(note = "") { console.log((bad ? `${bad} of ${n} failed` : `all ${n} passed`) + note); process.exit(bad ? 1 : 0); }
