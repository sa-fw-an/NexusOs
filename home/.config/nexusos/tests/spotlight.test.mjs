// node spotlight.test.mjs [quickshell folder] : places and their time zone (Zones.js), the file with the snippets (Snippets.js)
import { spawnSync } from "node:child_process";
import { load, read, eq, end } from "./lib.mjs";

const Z = load("spotlight/Zones.js", "place, FIND");
const zone = q => spawnSync("sh", ["-c", Z.FIND, "sh", Z.place(q), "%H:%M"], { encoding: "utf8" }).stdout.trim().split("|")[1]?.split(" ")[0] ?? "";
for (const [q, want] of [["au", "Australia/Sydney"], ["austral", "Australia/Sydney"], ["ca", "America/Toronto"], ["br", "America/Sao_Paulo"], ["russi", "Europe/Moscow"], ["Russia", "Europe/Moscow"], ["bangladesh", "Asia/Dhaka"], ["de", "Europe/Berlin"], ["paris", "Europe/Paris"], ["adelaide", "Australia/Adelaide"], ["sri lanka", "Asia/Colombo"], ["qqqq", ""]]) eq(`time in ${q}`, zone(q), want);
eq("place names as they are typed", ["São Paulo?", "the netherlands", " New  Delhi ", "Atlantis"].map(Z.place), ["sao paulo", "Europe/Amsterdam", "Asia/Kolkata", "atlantis"]);

const S = load("spotlight/Snippets.js", "parse, format, cleanName, put, remove");
const raw = "my notes\n\n## Address\nStreet 1\nTown\n\n## Code\n\\## not a name\n", data = S.parse(raw);
eq("snippets are read", data, { notes: "my notes", list: [{ name: "Address", text: "Street 1\nTown" }, { name: "Code", text: "## not a name" }] });
eq("written and read again: the same", [S.format(data), S.parse(S.format(data))], [raw, data]);
eq("lines from Windows, a name without text", S.parse("## A\r\nx\r\n## Empty\n\n").list, [{ name: "A", text: "x" }]); eq("no file yet", S.parse(""), { notes: "", list: [] });
const names = d => d.list.map(s => `${s.name}=${s.text}`), two = { notes: "", list: [{ name: "A", text: "1" }, { name: "B", text: "2" }] };
eq("new, replaced (Aa alike), renamed in its place, renamed onto another", [S.put(two, "C", "3"), S.put(two, "a", "9"), S.put(two, "Z", "1", "A"), S.put(two, "B", "1", "A")].map(names), [["A=1", "B=2", "C=3"], ["a=9", "B=2"], ["Z=1", "B=2"], ["B=1"]]);
eq("removed", names(S.remove(two, "A")), ["B=2"]); eq("a name is one line, 60 letters at most", [S.cleanName("  a \n b "), S.cleanName("x".repeat(99)).length], ["a b", 60]);
// ---- typing in Mission Control: the letters reach Spotlight on two ways, in any order (shell.qml)
{
    const src = read("spotlight/shell.qml"), fn = n => { const at = src.indexOf(`function ${n}(`); let i = src.indexOf("{", at), d = 0; do { d += src[i] === "{" ? 1 : src[i] === "}" ? -1 : 0; i++; } while (d); return at < 0 ? "" : src.slice(at, i); };
    const Qt = { Key_Backspace: 1, ControlModifier: 2, AltModifier: 4, MetaModifier: 8 };
    // word: what is typed; at: so many keys go to Mission, the first `sent` of them are sent at once and all of them after `late` more keys
    const run = (word, at, sent, late) => {
        const S = { open: false, mode: "", modeDirect: true, moreComing: false, typedHere: "", input: { text: "" }, moreLimit: { restart() {} }, enterSoon: { restart() { S.entered = !S.moreComing; } }, Qt, onQueryEdited() {}, show(m, q) { S.open = true; S.mode = m; S.input.text = q; } };
        new Function("S", `with (S) { ${fn("searchFrom")}; ${fn("noteTyped")}; S.searchFrom = searchFrom; S.noteTyped = noteTyped; }`)(S);
        const put = (t, c) => c === "\b" ? t.slice(0, -1) : t + c, all = [...word], first = n => all.slice(0, n).reduce(put, "");
        S.searchFrom(first(sent), false, false);
        all.slice(at).forEach((c, i) => {
            if (i === late) S.searchFrom(first(at), false, true);
            if (S.moreComing) S.noteTyped(c === "\b" ? { key: 1, text: "\b" } : { key: 9, modifiers: 0, text: c });
            S.input.text = put(S.input.text, c);
        });
        if (late >= all.length - at) S.searchFrom(first(at), false, true);
        return S.input.text;
    };
    for (const [word, want] of [["find", "find"], ["Firefox", "Firefox"], ["a b", "a b"], ["fiz\bnd", "find"], ["xy\b\ba b", "a b"]]) {
        const got = new Set();
        for (let at = 1; at <= word.length; at++) for (let sent = 1; sent <= at; sent++) for (let late = 0; late <= word.length - at; late++) got.add(run(word, at, sent, late));
        eq(`typed in Mission, every order: ${JSON.stringify(word)}`, [...got], [want]);
    }
}
end();
