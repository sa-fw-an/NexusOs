// Reads QML as a tree, just well enough to ask what a component is made of. Nothing is run.
import { readFileSync, readdirSync, statSync } from "node:fs";
import path from "node:path";

// comments and strings blanked, same length, so that brackets can be counted in it
function blank(s) {
    const out = s.split(""); let i = 0, last = "";
    const wipe = (a, b) => { for (let k = a; k < b; k++) if (out[k] !== "\n") out[k] = " "; };
    const code = until => {
        let depth = 0;
        while (i < s.length) {
            const c = s[i], d = s[i + 1];
            if (c === "/" && d === "/") { const a = i; while (i < s.length && s[i] !== "\n") i++; wipe(a, i); continue; }
            if (c === "/" && d === "*") { const a = i; i = s.indexOf("*/", i) + 2; if (i < 2) i = s.length; wipe(a, i); continue; }
            if (c === "'" || c === '"') { const a = i++; while (i < s.length && s[i] !== c) i += s[i] === "\\" ? 2 : 1; i++; wipe(a + 1, i - 1); last = c; continue; }
            if (c === "`") {
                i++;
                while (i < s.length && s[i] !== "`") {
                    if (s[i] === "\\") { wipe(i, i + 2); i += 2; }
                    else if (s[i] === "$" && s[i + 1] === "{") { out[i] = " "; i += 2; code("}"); i++; }
                    else { wipe(i, i + 1); i++; }
                }
                i++; last = "`"; continue;
            }
            if (c === "/" && /[=(,:!&|?{};\n]|^$/.test(last)) { // a regular expression
                const a = i++; let set = false;
                while (i < s.length && s[i] !== "\n" && (set || s[i] !== "/")) { if (s[i] === "[") set = true; if (s[i] === "]") set = false; i += s[i] === "\\" ? 2 : 1; }
                i++; wipe(a + 1, i - 1); last = "/"; continue;
            }
            if (c === "{") depth++;
            if (c === "}") { if (until && depth === 0) return; depth--; }
            if (!/\s/.test(c)) last = c;
            i++;
        }
    };
    code(); return out.join("");
}

// { type, id, line, props: { name: text }, declared: [names], kids: [], parent, file, on }
export function parse(source, file) {
    const s = source, b = blank(s); let i = 0;
    const starts = [0]; for (let k = 0; k < s.length; k++) if (s[k] === "\n") starts.push(k + 1);
    const line = at => { let lo = 0, hi = starts.length - 1; while (lo < hi) { const m = (lo + hi + 1) >> 1; if (starts[m] <= at) lo = m; else hi = m - 1; } return lo + 1; };
    const space = () => { while (i < b.length && /[\s;,]/.test(b[i])) i++; };
    const take = re => { re.lastIndex = i; const m = re.exec(b); if (m) i = re.lastIndex; return m; };
    const block = () => { let n = 0; do { if ("{[(".includes(b[i])) n++; if ("}])".includes(b[i])) n--; i++; } while (n > 0 && i < b.length); };
    const imports = [], inline = {};
    function object(type, parent, on) {
        const o = { type, id: "", line: line(i), props: {}, declared: [], kids: [], parent, file, on };
        i = b.indexOf("{", i) + 1;
        for (;;) {
            space();
            if (i >= b.length) return o;
            if (b[i] === "}") { i++; return o; }
            let m;
            if ((m = take(/component\s+(\w+)\s*:\s*([A-Z][\w.]*)\s*(?=\{)/y))) { inline[m[1]] = object(m[2], null); inline[m[1]].within = o; continue; }
            if ((m = take(/([A-Z][\w.]*)\s+on\s+([\w.]+)\s*(?=\{)/y))) { o.kids.push(object(m[1], o, m[2])); continue; }
            if ((m = take(/([A-Z][\w.]*)\s*(?=\{)/y))) { o.kids.push(object(m[1], o)); continue; }
            if (take(/(signal|enum)\b[^\n{(]*/y)) { if ("{(".includes(b[i])) block(); continue; }
            if (take(/function\s*\w*\s*/y)) { block(); i = b.indexOf("{", i); block(); continue; }
            if ((m = take(/((?:default\s+|readonly\s+|required\s+|final\s+)*)property\s+[\w.<>]+\s+(\w+)\s*/y))) { o.declared.push(m[2]); if (b[i] !== ":") continue; i++; value(o, m[2]); continue; }
            if ((m = take(/required\s+\w+/y))) continue;
            if ((m = take(/([\w.]+)\s*:/y))) { value(o, m[1]); continue; }
            if ((m = take(/([a-z][\w.]*)\s*(?=\{)/y))) { group(o, m[1]); continue; }
            i++;
        }
    }
    function group(o, name) { // font { family: ... }
        const g = object(name, o); for (const k in g.props) o.props[`${name}.${k}`] = g.props[k]; o.kids.push(...g.kids);
    }
    function value(o, name) {
        while (/[ \t\n\r]/.test(b[i] ?? "")) i++;
        const a = i; let m;
        if ((m = take(/([A-Z][\w.]*)\s*(?=\{)/y))) { const k = object(m[1], o); k.as = name; o.kids.push(k); o.props[name] = s.slice(a, i); return; }
        if (b[i] === "[" && /^\[\s*[A-Z][\w.]*\s*\{/.test(b.slice(i, i + 300))) {
            i++;
            for (;;) { space(); if (b[i] === "]" || i >= b.length) { i++; break; } if ((m = take(/([A-Z][\w.]*)\s*(?=\{)/y))) { const k = object(m[1], o); k.as = name; o.kids.push(k); } else i++; }
            o.props[name] = s.slice(a, i); return;
        }
        let n = 0;
        for (; i < b.length; i++) {
            const c = b[i];
            if ("{[(".includes(c)) n++;
            else if ("}])".includes(c)) { if (n === 0) break; n--; }
            else if (n === 0 && c === ";") break;
            else if (n === 0 && c === "\n") {
                const before = b.slice(a, i).trimEnd(), after = b.slice(i + 1).trimStart();
                if (!/([=+\-*\/%&|?:<>,.!]|=>)$/.test(before) && !/^([?:&|+*\/%.<>]|-\s|===?|!==?|else\b)/.test(after)) break;
            }
        }
        const text = s.slice(a, i).trim();
        if (name === "id") o.id = text; else o.props[name] = text;
        if (/\bcomponent\b/i.test(name)) return;
    }
    let root = null, m;
    while (i < b.length && !root) {
        space();
        if ((m = take(/import\s+([^\n;]+)/y))) { const t = s.slice(i - m[1].length, i).replace(/\/\/.*$/, "").trim(); const p = /^(\S+)(?:\s+[\d.]+)?(?:\s+as\s+(\w+))?/.exec(t); if (p) imports.push({ from: p[1], as: p[2] }); continue; }
        if (take(/pragma[^\n]*/y)) continue;
        if ((m = take(/([A-Z][\w.]*)\s*(?=\{)/y))) { root = object(m[1], null); break; }
        i++;
    }
    return { file, root, imports, inline, source: s };
}

export function* walk(o) { yield o; for (const k of o.kids) yield* walk(k); }

export function library(base) { // every QML file under the quickshell folder, and who is whose parent class
    const files = new Map(), byDir = new Map();
    const scan = d => { for (const n of readdirSync(d)) { const f = path.join(d, n); if (statSync(f).isDirectory()) { if (n !== ".git") scan(f); } else if (n.endsWith(".qml")) {
        const t = parse(readFileSync(f, "utf8"), path.relative(base, f)); if (!t.root) continue; files.set(t.file, t);
        const dir = path.dirname(t.file); if (!byDir.has(dir)) byDir.set(dir, {}); byDir.get(dir)[n.slice(0, -4)] = t; } } };
    scan(base);
    const config = f => f.split("/")[0];
    function find(type, file) { // the object a type name stands for in this file, or null for one of Qt or Quickshell
        const t = files.get(file); let as = "", name = type;
        if (type.includes(".")) { [as, name] = [type.slice(0, type.lastIndexOf(".")), type.slice(type.lastIndexOf(".") + 1)]; }
        if (!as && t.inline[name]) return { o: t.inline[name], file };
        if (as && !t.imports.some(i => i.as === as)) { const h = find(as, file); const hf = h && files.get(h.file); return hf?.inline[name] ? { o: hf.inline[name], file: h.file } : null; }
        if (!as) { const h = byDir.get(path.dirname(file))?.[name]; if (h) return { o: h.root, file: h.file }; }
        for (const i of t.imports) {
            if (as ? i.as !== as : i.as) continue;
            const dir = i.from.startsWith('"') ? path.join(path.dirname(file), i.from.slice(1, -1)) : i.from.startsWith("qs.") || i.from === "qs" ? path.join(config(file), ...i.from.split(".").slice(1)) : null;
            const h = dir && byDir.get(dir)?.[name]; if (h) return { o: h.root, file: h.file };
        }
        return null;
    }
    function chain(o) { // the object, then the roots of its types, up to one of Qt: [{ o, ... }], builtin
        const list = [o]; let at = o, file = o.file;
        for (let n = 0; n < 12; n++) { const h = find(at.type, file); if (!h || list.includes(h.o)) return { list, builtin: at.type.split(".").pop() }; list.push(h.o); at = h.o; file = h.file; }
        return { list, builtin: "" };
    }
    return { files, find, chain };
}
