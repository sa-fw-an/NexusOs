// node spotlight.test.mjs [spotlight folder] : words every search must survive (Rank.js), places and their time zone (Zones.js)
import { readFileSync } from "node:fs";
import { spawnSync } from "node:child_process";
import path from "node:path";
const Q = process.argv[2] ?? path.join(import.meta.dirname, "../../quickshell/spotlight");
const load = (f, names) => new Function(readFileSync(`${Q}/${f}`, "utf8").replace(/^\.pragma.*$/m, "") + `;return {${names}}`)();
let bad = 0, n = 0;
const eq = (what, got, want) => { n++; if (got !== want) { bad++; console.log("FAIL", what, "\n  got ", got, "\n  want", want); } };

const R = load("Rank.js", "plain, settings, app, forget");
for (const q of ["constructor", "toString", "valueOf", "hasOwnProperty", "__proto__"]) {
    let got;
    try { R.settings(q, [{ name: "About", title: "About", words: [] }], []); got = R.plain(q); } catch (e) { got = String(e); }
    eq(`search for ${q}`, got, q === "__proto__" ? "proto" : q.toLowerCase());
}
for (const [name, want] of [["report_2024.pdf", "report 2024 pdf"], ["Tax (final)", "tax final"], ["Date & time", "date time"], ["C++", "c++"], ["Größe", "große"], ["日本語.txt", "日本語 txt"], ["বাংলা_নোট", "বাংলা নোট"], ["🎉party", "party"]]) eq(`words of ${name}`, R.plain(name), want.normalize("NFD").replace(/[\u0300-\u036f]/g, ""));
// QML's engine takes \p{L} without an error and never matches it, which node does not show
for (const f of ["Rank.js", "Calc.js", "Remind.js", "Zones.js", "Snippets.js", "SearchMatch.js"]) eq(`${f}: no pattern with \\p{}`, /\\p\{[^\n]*\/[a-z]*u/.test(readFileSync(`${Q}/${f}`, "utf8").replace(/^\s*\/\/.*$/gm, "")), false);
eq("the same again", R.plain("Wi-Fi") + R.plain("Wi-Fi"), "wifiwifi"); R.forget(); eq("nothing typed", R.plain(""), "");

const Z = load("Zones.js", "place, FIND");
const zone = q => spawnSync("sh", ["-c", Z.FIND, "sh", Z.place(q), "%H:%M"], { encoding: "utf8" }).stdout.trim().split("|")[1]?.split(" ")[0] ?? "";
for (const [q, want] of [["au", "Australia/Sydney"], ["austral", "Australia/Sydney"], ["ca", "America/Toronto"], ["br", "America/Sao_Paulo"], ["russi", "Europe/Moscow"], ["Russia", "Europe/Moscow"], ["bangladesh", "Asia/Dhaka"], ["de", "Europe/Berlin"], ["paris", "Europe/Paris"], ["adelaide", "Australia/Adelaide"], ["sri lanka", "Asia/Colombo"], ["qqqq", ""]]) eq(`time in ${q}`, zone(q), want);
console.log(bad ? `${bad} of ${n} failed` : `all ${n} passed`); process.exit(bad ? 1 : 0);
