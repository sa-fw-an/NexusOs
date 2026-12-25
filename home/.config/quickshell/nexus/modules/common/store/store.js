.pragma library
// The rules for reading and writing the user's files (SafeFile.qml, SafeStore.qml). No Qt in here: tests/store.test.mjs
// runs it with node.

// saves what is still waiting; one entry for every open SafeFile
const atEnd = [];
// "all defaults", one entry for every SafeStore: path => () => true when done
const resets = {};
const shared = { closed: false, unsaved: [] };

function isObject(v) { return v !== null && typeof v === "object" && !Array.isArray(v); }

// kind: "object" | "array" | "text". A crash can leave a file empty, cut off or filled with zero bytes.
function valid(text, kind) {
    if (text.indexOf("\0") >= 0) return false;
    if (kind === "text") return true;
    let v;
    try { v = JSON.parse(text); } catch (e) { return false; }
    return kind === "array" ? Array.isArray(v) : isObject(v);
}

// The part of a cut-off or damaged JSON text that can still be read ("" = nothing): cut after the last whole value,
// then close what is open.
function salvage(text, kind) {
    if (kind === "text") return text.replace(/\0+/g, "");
    const open = [], cuts = [];
    let inString = false;
    for (let i = 0; i < text.length; i++) {
        const c = text[i];
        if (inString) {
            if (c === "\\") i++;
            else if (c === "\"") inString = false;
            continue;
        }
        if (c === "\"") inString = true;
        else if (c === "{" || c === "[") { open.push(c === "{" ? "}" : "]"); cuts.push([i + 1, open.slice().reverse().join("")]); }
        else if (c === "}" || c === "]") { open.pop(); cuts.push([i + 1, open.slice().reverse().join("")]); }
        else if (c === ",") cuts.push([i, open.slice().reverse().join("")]);
    }
    for (let n = cuts.length - 1; n >= Math.max(0, cuts.length - 400); n--) {
        const t = text.slice(0, cuts[n][0]) + cuts[n][1];
        if (valid(t, kind)) return Object.keys(JSON.parse(t)).length > 0 ? t : "";
    }
    return "";
}

// A whole file that suddenly lacks a lot: "{}", or half of the groups gone. `text` = the file, `from` = the values before
// (the running shell, or the good copy at the start). Only for files in which the shell always writes every key, so
// nothing the shell or its Settings do can look like this, a reset neither (it writes the defaults).
// The line: at least one of the missing values had been changed by the user, and
//   everything is missing, or a fifth of all values (3 at least, out of two groups or more), or a fifth of the top
//   groups (3 at least).
// Below it lies a hand edit: a key or one whole group taken out on purpose goes back to its default (the largest group
// holds 19 % of the settings). Keys that only one version knows are
// few, and `from` never has the ones a newer version adds. Whatever the file still has is kept as it is, only what is
// missing comes from `from`; so a wrong alarm brings back removed keys and costs nothing else.
// null = no such loss, otherwise { text, lost }.
function refill(text, from, defaults) {
    if (!valid(text, "object") || !valid(from, "object")) return null;
    let all = 0, missing = 0, changed = 0;
    const count = (v, d) => {
        if (isObject(v) && Object.keys(v).length > 0) { for (const k of Object.keys(v)) count(v[k], isObject(d) ? d[k] : undefined); return; }
        missing++;
        if (d === undefined || !same(v, d)) changed++;
    };
    const walk = (t, f, d) => {
        const out = {};
        for (const k of Object.keys(t)) out[k] = t[k];
        for (const k of Object.keys(f)) {
            const dk = isObject(d) ? d[k] : undefined;
            if (isObject(f[k]) && Object.keys(f[k]).length > 0 && isObject(t[k])) { out[k] = walk(t[k], f[k], dk); continue; }
            if (t[k] !== undefined && !(isObject(f[k]) && !isObject(t[k]))) { all += leaves(f[k]); continue; }
            const before = missing;
            count(f[k], dk);
            all += missing - before;
            out[k] = f[k];
        }
        return out;
    };
    const t = JSON.parse(text), f = JSON.parse(from), whole = walk(t, f, defaults);
    const groups = Object.keys(f), gone = groups.filter(k => t[k] === undefined || isObject(f[k]) && !isObject(t[k])).length;
    const hit = groups.filter(k => lacks(t[k], f[k])).length;
    if (changed === 0 || !(missing === all || missing >= 3 && hit >= 2 && missing >= all / 5 || gone >= 3 && gone >= groups.length / 5)) return null;
    return { text: format(whole), lost: missing };
}
// a fifth or more of the keys is not there at all
function sparse(text, defaults) {
    if (!valid(text, "object")) return true;
    const gone = (t, d) => t === undefined ? leaves(d) : isObject(d) && isObject(t) ? Object.keys(d).reduce((n, k) => n + gone(t[k], d[k]), 0) : 0;
    return gone(JSON.parse(text), defaults) >= leaves(defaults) / 5;
}
function lacks(t, f) {
    if (t === undefined) return true;
    if (!isObject(f) || Object.keys(f).length === 0) return false;
    return !isObject(t) || Object.keys(f).some(k => lacks(t[k], f[k]));
}
function leaves(v) {
    if (v === null || typeof v !== "object" || Object.keys(v).length === 0) return 1;
    return Object.keys(v).reduce((n, k) => n + leaves(v[k]), 0);
}
// a third or more of what was there is gone: the copy from before is worth keeping
function shrunk(old, now, kind) {
    if (kind !== "text" && valid(old, kind) && valid(now, kind)) { const n = leaves(JSON.parse(old)); return n > 1 && leaves(JSON.parse(now)) <= n * 2 / 3; }
    return old.trim().length >= 20 && now.trim().length <= old.trim().length * 2 / 3;
}

// Another program read the file before our last write and put its copy back after it: is something of ours gone by that?
// before = the file before our write, ours = what we wrote, theirs = the file now
// atOnce = they can hardly have seen ours yet: then a third value counts as well, later it is their wish
function undone(before, ours, theirs, kind, atOnce) {
    if (kind === "text" || !valid(before, kind) || !valid(ours, kind) || !valid(theirs, kind)) return theirs !== ours;
    const walk = (b, o, t) => {
        if (same(o, b) || same(o, t)) return false;
        if (isObject(o) && isObject(b) && isObject(t)) return Object.keys(o).some(k => walk(b[k], o[k], t[k]));
        return atOnce || Array.isArray(o) || same(t, b);
    };
    return walk(JSON.parse(before), JSON.parse(ours), JSON.parse(theirs));
}

function sorted(v) {
    if (Array.isArray(v)) return v.map(sorted);
    if (!isObject(v)) return v;
    const out = {};
    for (const k of Object.keys(v).sort()) out[k] = sorted(v[k]);
    return out;
}
function same(a, b) { return JSON.stringify(sorted(a)) === JSON.stringify(sorted(b)); }

// Two writers: base = what both started from, ours = the values in this shell, theirs = the file now.
// A value we changed since base is ours, every other one is theirs. Lists and the insides of free-form values
// (anything that is not a section of `shape`) count as one value. `ours` has the sections of the shell only, so a key
// this version does not know (a newer version's, or one added by hand) is always kept as the file has it.
// A known key that is missing from the file goes back to its default, as it would at the next start.
// Changed by both: ours, or theirs when `later` says that they were the last.
function merge(base, ours, theirs, defaults, later) {
    const out = {};
    for (const k of Object.keys(ours)) {
        const o = ours[k], d = isObject(defaults) ? defaults[k] : undefined;
        const b = isObject(base) ? base[k] : undefined, t = theirs[k];
        if (o instanceof Section) out[k] = merge(b, o, isObject(t) ? t : {}, d, later);
        else if (b !== undefined && !same(o, b) && !(later && t !== undefined && !same(t, b))) out[k] = o;
        else out[k] = t !== undefined ? t : d !== undefined ? d : o;
    }
    for (const k of Object.keys(theirs)) if (!(k in ours)) out[k] = theirs[k];
    return out;
}
// did both change the same value, to something different?
function conflict(base, ours, theirs) {
    return Object.keys(ours).some(k => {
        const o = ours[k], b = isObject(base) ? base[k] : undefined, t = theirs[k];
        if (o instanceof Section) return conflict(b, o, isObject(t) ? t : {});
        return b !== undefined && t !== undefined && !same(o, b) && !same(t, b) && !same(o, t);
    });
}
// a section of the settings (a JsonObject), told apart from a free-form value that happens to be an object
function Section() {}

// ours, plus the keys of the file this version does not know
function withUnknown(ours, file) {
    const out = {};
    for (const k of Object.keys(ours)) out[k] = ours[k] instanceof Section ? withUnknown(ours[k], isObject(file) && isObject(file[k]) ? file[k] : {}) : ours[k];
    if (isObject(file)) for (const k of Object.keys(file)) if (!(k in ours)) out[k] = file[k];
    return out;
}

// `value` in the type of `like`; undefined = does not fit
function fit(value, like) {
    if (like === null || like === undefined || value === undefined) return value;
    if (Array.isArray(like)) return Array.isArray(value) ? value : undefined;
    if (typeof like === typeof value && !Array.isArray(value)) return value === null ? undefined : value;
    if (typeof like === "number" && typeof value === "string" && value.trim() !== "" && isFinite(Number(value))) return Number(value);
    if (typeof like === "string" && typeof value === "number") return `${value}`;
    if (typeof like === "boolean" && (value === 0 || value === 1)) return value === 1;
    if (typeof like === "boolean" && (value === "true" || value === "false")) return value === "true";
    return undefined;
}

function format(v) { return JSON.stringify(sorted(v), null, 4) + "\n"; }
