// node store.test.mjs [path of store.js]: the rules for reading and writing the user's files
import fs from "node:fs"; import path from "node:path"; import assert from "node:assert/strict"; import test from "node:test";
const here = path.dirname(new URL(import.meta.url).pathname);
const file = process.env.STORE_JS ?? path.join(here, "../../quickshell/nexus/modules/common/store/store.js");
const S = new Function(fs.readFileSync(file, "utf8").replace(".pragma library", "") + "\nreturn { valid, salvage, merge, withUnknown, fit, format, same, Section };")();
const sec = o => { const s = new S.Section(); for (const k in o) s[k] = o[k]; return s; };

test("damaged texts are seen", () => {
    for (const t of ["", "\0\0\0", "{\"a\":1", "[]", "null", "3", "{\"a\":1}\0"]) assert.equal(S.valid(t, "object"), false, JSON.stringify(t));
    for (const t of ["", "{}", "null", "[1"]) assert.equal(S.valid(t, "array"), false, t);
    assert.ok(S.valid("", "text") && S.valid("[]", "array") && S.valid("{}", "object") && !S.valid("a\0", "text"));
});
test("a file cut at any place gives back every whole value before the cut", () => {
    const v = { a: "x,y}\"\\", b: [1, 2, { c: "]" }], d: { e: true } }, t = JSON.stringify(v);
    for (let i = 0; i < t.length; i++) {
        const r = S.salvage(t.slice(0, i), "object");
        if (r === "") { assert.ok(i < 16, `nothing left at ${i}`); continue; }
        const p = JSON.parse(r); assert.equal(p.a, v.a);
        if (i > t.indexOf("\"d\"")) assert.deepEqual(p.b, v.b);
    }
});
test("two writers: each change is kept, the rest follows the file", () => {
    const base = { d: { h: 60, m: 1 }, l: [1], v: { x: 1, y: 2 } };
    const ours = sec({ d: sec({ h: 77, m: 1 }), l: [1], v: { x: 1 } });
    assert.deepEqual(S.merge(base, ours, { d: { h: 60, m: 2, n: "new" }, l: [1, 2], v: { x: 1, y: 2 }, z: 5 }, base), { d: { h: 77, m: 2, n: "new" }, l: [1, 2], v: { x: 1 }, z: 5 });
    assert.deepEqual(S.merge(base, sec({ d: sec({ h: 60, m: 9 }), l: [1], v: {} }), {}, sec({ d: sec({ h: 60, m: 1 }), l: [], v: {} })), { d: { h: 60, m: 9 }, l: [], v: {} });
});
test("keys of a newer version survive, removed keys of a free-form value stay away", () => {
    assert.deepEqual(S.withUnknown(sec({ a: 1, s: sec({ b: 2 }), v: { q: 1 } }), { a: 0, s: { b: 0, nb: 3 }, v: { q: 0, old: 1 }, n: 4 }), { a: 1, s: { b: 2, nb: 3 }, v: { q: 1 }, n: 4 });
});
test("wrong types do not fit", () => {
    assert.equal(S.fit("tall", 60), undefined); assert.equal(S.fit("5", 60), 5); assert.equal(S.fit("x", [1]), undefined);
    assert.equal(S.fit(null, "a"), undefined); assert.equal(S.fit(5, true), undefined); assert.equal(S.fit("true", false), true); assert.equal(S.fit({}, 1), undefined);
});
