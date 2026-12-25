// node settings-links.test.mjs [quickshell folder] : every menu entry and button that opens a page of Settings names one that exists,
// and an entry that is called like a page opens that page
import { readFileSync, readdirSync } from "node:fs";
const Q = (process.argv[2] ?? process.env.HOME + "/.config/quickshell") + "/nexus";
const key = s => s.toLowerCase().replace(/[^a-z0-9]/g, "");
const pages = [...readFileSync(`${Q}/modules/settings/SettingsPages.qml`, "utf8").matchAll(/\{ name: "([^"]+)", icon: "([^"]+)"[^}]*?component:[^}]*?\}/gs)]
    .map(m => ({ name: m[1], icon: m[2], keys: [key(m[1]), ...[...(m[0].match(/aliases: \[([^\]]*)\]/)?.[1] ?? "").matchAll(/"([^"]+)"/g)].map(a => a[1])] }));
let bad = 0, n = 0;
const no = (...a) => { bad++; console.log("FAIL", ...a); };
if (pages.length < 20) no("pages read:", pages.length);
for (const f of readdirSync(Q, { recursive: true }).filter(f => /\.(qml|js|py|sh)$/.test(f) && !f.startsWith("modules/settings/"))) {
    readFileSync(`${Q}/${f}`, "utf8").split("\n").forEach((line, i) => {
        if (/^\s*(\/\/|#|\*)/.test(line)) return;
        for (const m of line.matchAll(/(?:settingsScript, |"settings", "open", |settings\/open\.sh )"?([A-Za-z][\w -]*)"/g)) {
            n++;
            const page = pages.find(p => p.keys.includes(key(m[1])));
            if (!page) { no(`${f}:${i + 1}: no page "${m[1]}"`); continue; }
            const glyph = line.match(/icon: "([^"]+)"/)?.[1], own = pages.find(p => p.icon === glyph);      // the entry wears the sign of a page
            if (own && own !== page) no(`${f}:${i + 1}: the entry "${line.match(/tr\("([^"]+)"/)?.[1]}" opens ${page.name}, not ${own.name}`);
        }
    });
}
if (n < 8) no("only", n, "links found");
console.log(bad ? `${bad} wrong of ${n}` : `all ${n} links right`); process.exit(bad ? 1 : 0);
