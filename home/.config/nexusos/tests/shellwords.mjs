// commands(text): the programs that a piece of shell text starts, without its own functions. Knows quotes, $( ), heredocs, case, arrays, and
// wrappers such as nice or timeout; a name made while it runs ("$tool") is not seen.
const KEEP = new Set("if then else elif while until do ! time {".split(" ")), WRAP = new Set("exec sudo pkexec nohup setsid setpriv nice ionice timeout env systemd-run stdbuf uwsm-app".split(" "));
export function commands(src) {
    const found = new Set(), own = new Set([...src.matchAll(/(?:^|[\s;])(?:function\s+)?([\w-]+)\s*\(\)/gm)].map(m => m[1]));
    src = src.replace(/^exit\n[^]*/m, ""); // data may follow
    let i = 0;
    const until = (open, close) => { let d = 1; while (i < src.length && d) { if (src[i] === "\\") i++; else if (src.startsWith("$(", i) && open !== "((") { i += 2; run(")"); continue; } else if (src.startsWith(open, i)) d++, i += open.length - 1; else if (src.startsWith(close, i)) d--, i += close.length - 1; i++; } };
    const inside = () => { // after a $
        if (src.startsWith("$((", i)) { i += 3; until("((", "))"); }
        else if (src.startsWith("$(", i)) { i += 2; run(")"); }
        else if (src.startsWith("${", i)) { i += 2; until("{", "}"); }
        else i++;
    };
    const word = () => { // [text, was all plain text]
        let t = "", plain = true, quoted = false;
        while (i < src.length && !/[\s;|&()<>]/.test(src[i])) {
            const c = src[i];
            if (c === "\\") { t += src[i + 1] ?? ""; i += 2; }
            else if (c === "'") { const e = src.indexOf("'", i + 1); t += src.slice(i + 1, e < 0 ? undefined : e); i = e < 0 ? src.length : e + 1; quoted = true; }
            else if (c === '"') { i++; quoted = true; while (i < src.length && src[i] !== '"') { if (src[i] === "\\") { t += src[i + 1]; i += 2; } else if (src[i] === "$" && /[({\w@*#?!-]/.test(src[i + 1] ?? "")) { const s = i; inside(); t += src.slice(s, i); plain = false; } else if (src[i] === "`") { i++; run("`"); plain = false; } else t += src[i++]; } i++; }
            else if (c === "$") { const s = i; inside(); t += src.slice(s, i); plain = false; }
            else if (c === "`") { i++; run("`"); plain = false; }
            else { t += c; i++; }
        }
        return [t, plain, quoted];
    };
    const list = () => { i++; while (i < src.length && src[i] !== ")") { if (/\s/.test(src[i])) i++; else if (src[i] === "#") { while (i < src.length && src[i] !== "\n") i++; } else { const b = i; word(); if (b === i) i++; } } i++; };
    function run(end) {
        let cmd = true, wrap = false, kind = "", shell = 0, first = "", docs = [], cases = 0;
        const pattern = () => { while (i < src.length) { if (/\s/.test(src[i])) { i++; continue; } if (src[i] === "#") { while (i < src.length && src[i] !== "\n") i++; continue; } break; } if (/^esac\b/.test(src.slice(i, i + 5))) return; while (i < src.length && src[i] !== ")") { if (src[i] === '"' || src[i] === "'") i = src.indexOf(src[i], i + 1); i++; } i++; };
        while (i < src.length) {
            const c = src[i];
            if (c === end) { i++; return; }
            if (c === "\\" && src[i + 1] === "\n") { i += 2; continue; }
            if (c === "\n") { i++; for (const d of docs) { const m = new RegExp(`^\\t*${d}$`, "m"), r = src.slice(i), at = r.search(m); i = at < 0 ? src.length : i + at + r.slice(at).match(m)[0].length; } docs = []; cmd = true; wrap = false; shell = 0; continue; }
            if (/\s/.test(c)) { i++; continue; }
            if (c === "#") { while (i < src.length && src[i] !== "\n") i++; continue; }
            if (src.startsWith("<<<", i)) { i += 3; while (src[i] === " ") i++; word(); continue; }
            const doc = src.slice(i, i + 60).match(/^<<-?\s*(["']?)(\w+)\1/); if (doc) { docs.push(doc[2]); i += doc[0].length; continue; }
            if (/^[<>]\(/.test(src.slice(i, i + 2))) { i += 2; run(")"); continue; }
            const redir = src.slice(i, i + 5).match(/^(\d*[<>]{1,2}[&|]?|&>>?)\s*/); if (redir) { i += redir[0].length; while (src[i] === " ") i++; if (/^[<>]\(/.test(src.slice(i, i + 2))) continue; word(); continue; }
            if (src.startsWith("((", i)) { i += 2; until("((", "))"); cmd = false; continue; }
            if (cmd && src.startsWith("[[", i)) { i += 2; while (i < src.length && !src.startsWith("]]", i)) { if (/[()<>|&;\s]/.test(src[i])) i++; else word()[0]; } i += 2; cmd = false; continue; }
            if (/[;|&()]/.test(c)) { if (src.startsWith(";;", i) && cases) { i += 2; if (src[i] === "&") i++; pattern(); } else { i++; if (c === "(") { run(")"); cmd = false; continue; } } cmd = true; wrap = false; shell = 0; continue; }
            const at = i, [t, plain, quoted] = word();
            if (i === at) { i++; continue; }
            if (kind === "case" && t === "in" && !quoted) { kind = ""; cases++; pattern(); cmd = true; continue; }
            if (shell && /^-\w*c$/.test(t)) { shell = 2; continue; }
            if (shell === 2) { for (const w of commands(t)) if (!own.has(w)) found.add(w); shell = 0; continue; }
            if (/=$/.test(t) && src[i] === "(") { list(); continue; }
            if (!cmd || /^\{\w+\}$/.test(t)) continue;
            if (/^\w+(\[[^\]]*\])?\+?=/.test(t)) {  continue; }
            if (!quoted && KEEP.has(t)) continue;
            if (!quoted && t === "case") { kind = "case"; cmd = false; continue; }
            if (!quoted && t === "esac") { cases = Math.max(0, cases - 1); cmd = false; continue; }
            if (!quoted && (t === "for" || t === "select" || t === "function")) { cmd = false; continue; }
            if (t === "}" || t === "fi" || t === "done") { cmd = false; continue; }
            if (wrap && (/^-/.test(t) || /^([\d.]+[smh]?|[A-Z][A-Z0-9]+)$/.test(t) || !plain && /^\$/.test(t) && !quoted)) continue;
            if (WRAP.has(t)) { found.add(t); wrap = true; continue; }
            if (plain && src[i] !== "(") found.add(t);
            cmd = false; if (/^(ba)?sh$/.test(t)) shell = 1;
        }
    }
    run("");
    return [...found].filter(w => !own.has(w));
}

// the text of an expression that starts at i: 'a' + b + `c ${d}` or "a" .. b, up to the next comma or bracket; what is not written there is "$x"
export function written(src, i, place = false) {
    let out = "", d = 0;
    for (;;) {
        while (/\s/.test(src[i] ?? "")) i++;
        const c = src[i], long = src.startsWith("[[", i);
        if (c === undefined || (!d && /[,)\]};]/.test(c))) return place ? [out, i] : out;
        if (long) { const e = src.indexOf("]]", i); out += src.slice(i + 2, e); i = e + 2; }
        else if (c === "[" && !out) { // a list of lines
            const lines = [];
            for (i++; i < src.length && src[i] !== "]";) { const [t, next] = written(src, i, true); lines.push(t); i = next; if (src[i] !== ",") break; i++; while (/\s/.test(src[i] ?? "")) i++; }
            out = lines.join("\n"); i++;
        } else if (c === '"' || c === "'" || c === "`") {
            let j = i + 1;
            while (j < src.length && src[j] !== c) j += src[j] === "\\" ? 2 : 1;
            out += src.slice(i + 1, j).replace(/\\n/g, "\n").replace(/\\(["'`$\\])/g, "$1"); i = j + 1;
        } else {
            const b = i;
            while (i < src.length && !/["'`]/.test(src[i])) { if (/[([{]/.test(src[i])) d++; else if (/[)\]}]/.test(src[i])) { if (!d) break; d--; } else if (!d && /[,;+]/.test(src[i]) || src.startsWith("..", i)) break; i++; }
            if (/\w/.test(src.slice(b, i))) out += out || /\W/.test(/["'`](.?)/.exec(src.slice(i))?.[1] ?? "") ? "$x" : "$x ";
            while (src[i] === "+" || src[i] === ".") i++;
            if (i === b) i++;
        }
    }
}
