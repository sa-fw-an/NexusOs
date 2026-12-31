// node exists.test.mjs [quickshell folder] : what the desktop refers to is there. Every option in the defaults is read somewhere, and each one that
// Settings writes has a reader outside Settings; no code asks for an option without a default; every IPC call, global shortcut and file named in key
// files, scripts and QML exists. An exception stands in a list below with its reason, and fails when it is not needed any more.
import { readFileSync, readdirSync, statSync, existsSync } from "node:fs";
import path from "node:path";
import { Q, read, eq, ok, end } from "./lib.mjs";
const HOME = path.resolve(Q, "../.."), C = path.basename(path.resolve(Q, "..")); // .config
const repo = existsSync(path.join(HOME, "../packages/neutral")); // else a computer in use: other programs and own files stand beside ours there
const none = (rule, wrong) => eq(rule, [...new Set(wrong)].sort(), []);
// an exception counts as needed when the rule would fail without it
const but = (rule, wrong, list) => {
    none(rule, wrong.filter(w => !Object.keys(list).some(k => w === k || w.startsWith(k + " "))));
    if (repo) none(`${rule}: an exception that is not needed any more`, Object.keys(list).filter(k => !wrong.some(w => w === k || w.startsWith(k + " "))));
};

// ---- all the text that runs, without comments
const SKIP = /(^|\/)(\.git|__pycache__|tests|translations|node_modules|backup-original|icons)\/|\.(bak|pre-|orig)|^src\/nexus-(brand|rdp|libinput)\//;
const TOP = [`${C}/quickshell`, `${C}/hypr`, `${C}/nexusos`, `${C}/matugen`, `${C}/kitty`, ".local/share/nautilus-python", ...(repo ? [`${C}/systemd/user`, ".local/bin", ".local/share/applications"] : [])];
const shellOf = f => /\/quickshell\/([\w-]+)\//.exec(f)?.[1] ?? "";
const kind = (f, t) => /\.(qml|js)$/.test(f) ? "qml" : /\.lua$/.test(f) ? "lua" : /\.(sh|py|desktop|service|timer|path|conf|toml)$/.test(f) || /^#!/.test(t) ? "script" : "";
const plain = { qml: t => t.replace(/\/\*[\s\S]*?\*\//g, "").replace(/(^|[\s;{}),])\/\/.*$/gm, "$1"), lua: t => t.replace(/--(?![a-z]).*$/gm, ""), script: t => t.replace(/^\s*[#;].*$/gm, "") };
const code = [];
for (const top of TOP) if (existsSync(`${HOME}/${top}`)) for (const f of readdirSync(`${HOME}/${top}`, { recursive: true })) {
    const p = `${top}/${f}`;
    if (SKIP.test(p) || !statSync(`${HOME}/${p}`, { throwIfNoEntry: false })?.isFile() || /\.(png|webp|jpg|svg|ttf|qsb|json|md|frag|vert)$/.test(f)) continue;
    const t = readFileSync(`${HOME}/${p}`, "utf8"), k = kind(f, t);
    if (k) code.push({ f: p, name: path.basename(f), k, t: plain[k](t), settings: p.includes("/modules/settings/") });
}
ok("the source was read", code.length > 300);
// Such a pattern throws when it is made, but only in QML: node reads it, so no other test here sees it
none("patterns that QML's engine cannot read (look-behind, \\p{...})", code.filter(c => c.k === "qml" && /\(\?<[=!]|\\p\{/.test(c.t)).map(c => c.f));
none("functions that QML's engine does not have", code.filter(c => c.k === "qml"
    && /\.(trimEnd|trimStart|replaceAll|flat|flatMap|findLast|findLastIndex|matchAll|toSorted|toReversed)\(|Object\.(fromEntries|hasOwn)\(|\.at\(-?\d+\)|\bIntl\./.test(c.t)).map(c => c.f));

// ---- options: the leaves of Config.qml, as "bar.workspaces.shown"
const leaves = [], up = [];
const adapter = read("nexus/modules/common/Config.qml");
for (const l0 of adapter.slice(adapter.indexOf("JsonAdapter {")).split("\n")) {
    const l = l0.replace(/"(?:[^"\\]|\\.)*"/g, '""').replace(/\/\/.*$/, ""), more = (l.match(/[{[]/g) ?? []).length - (l.match(/[}\]]/g) ?? []).length;
    const section = /^\s*property JsonObject (\w+): JsonObject \{(.*)$/.exec(l), one = /^\s*property (?:list<\w+>|\w+) (\w+)/.exec(l);
    if (section) {
        up.push(section[1]);
        for (const m of section[2].matchAll(/property (?:list<\w+>|\w+) (\w+)/g)) leaves.push([...up, m[1]].join("."));
        if (section[2].includes("}")) up.pop();
    } else if (typeof up.at(-1) === "number") { up.push(up.pop() + more); if (up.at(-1) <= 0) up.pop(); } // inside a value of many lines
    else if (one) { leaves.push([...up, one[1]].join(".")); if (more > 0) up.push(more); }
    else if (/^\s*\}/.test(l)) up.pop();
}
ok("the options were read", leaves.length > 250 && leaves.includes("time.format") && leaves.includes("bar.workspaces.shown"));
const known = new Set(leaves), sections = new Set(leaves.flatMap(l => l.split(".").slice(0, -1).map((_, i, a) => a.slice(0, i + 1).join("."))));
const direct = {}, whole = {}, written = {}, strange = []; // option -> files that read it; section -> files that hold it; option -> settings that write it
const put = (o, k, v) => (o[k] ??= new Set()).add(v);
const shell = code.filter(c => c.k === "qml" && !/common\/(Config|OldDefaults)\.qml$/.test(c.f));
for (const c of shell) {
    if (c.settings || /\/welcome\.qml$/.test(c.f)) for (const m of c.t.matchAll(/\bpath: "([\w.]+)"/g)) if (known.has(m[1])) put(written, m[1], c);
    for (const m of c.t.matchAll(/\bConfig\??\.options((?:\??\.\w+)*)(\s*=(?!=)|\s*[-+]=)?/g)) {
        const s = m[1].replace(/\?/g, "").split(".").filter(x => x);
        let n = s.length;
        while (n && !known.has(s.slice(0, n).join(".")) && !sections.has(s.slice(0, n).join("."))) n--;
        const p = s.slice(0, n).join(".");
        if (known.has(p)) { if (!m[2]) put(direct, p, c); else if (c.settings) put(written, p, c); }
        else { put(whole, p, c); if (n < s.length && !(n && /^(length|onChanged)$/.test(s[n]))) strange.push(`${s.join(".")} (${c.name})`); }
    }
}
// read directly, through a variable that holds the section, or by a script (the last two names next to each other)
const readers = p => {
    const s = p.split("."), out = new Set(direct[p] ?? []);
    for (let i = s.length - 1; i >= 0; i--) for (const c of whole[s.slice(0, i).join(".")] ?? [])
        if (new RegExp(`\\.${s.slice(i).join("\\??\\.")}\\b(?!\\s*=[^=])`).test(c.t)) out.add(c);
    const near = new RegExp(s.slice(-2).map(x => `\\b${x}\\b`).join("\\W{1,6}(?:get\\(\\W*)?"));
    for (const c of code) if ((c.k !== "qml" || shellOf(c.f) !== "nexus") && near.test(c.t)) out.add(c); // Spotlight and Mission Control read the file itself
    return [...out];
};
const BY_NAME = "read by the name of the widget (AbstractBackgroundWidget: configEntryName)", OLD = "read by the name of the widget when an old file is taken over (WidgetRegistry: migrate)";
but("option: nobody reads it", leaves.filter(p => !readers(p).length), {
    "background.widgets.weather.placementStrategy": BY_NAME, "background.widgets.weather.x": BY_NAME, "background.widgets.weather.y": BY_NAME,
    ...Object.fromEntries(["serverStatus", "network", "audioBars"].flatMap(w => ["enable", "skin", "x", "y"].map(k => [`background.widgets.${w}.${k}`, OLD]))),
    "migrated.defaults": "the note of OldDefaults.qml",
});
but("option: Settings writes it, nobody outside Settings reads it", Object.keys(written).filter(p => !readers(p).some(c => !c.settings)), {
    "background.widgets.clock.placementStrategy": BY_NAME,
    "sharing.rdpTunnelHostname": "the Sharing page itself shows the command with it",
});
ok("the options that Settings writes were found", Object.keys(written).length > 150);
none("option: used without a default in Config.qml", strange);
const shipped = path.join(HOME, C, "nexusos/config.json");
if (repo) {
    const flat = (o, up) => Object.entries(o).flatMap(([k, v]) => v && typeof v === "object" && !Array.isArray(v) ? flat(v, `${up}${k}.`) : [up + k]);
    none("option: in the installed config.json, but gone from Config.qml", flat(JSON.parse(readFileSync(shipped, "utf8")), "").filter(p => !known.has(p) && !leaves.some(l => p.startsWith(l + "."))));
}

// ---- IPC: target and function of every call
const ipc = {}, body = (t, i) => { let d = 1, j = i; while (d && j < t.length) { if (t[j] === "{") d++; else if (t[j] === "}") d--; j++; } return t.slice(i, j); };
const handlers = code.filter(c => /^(import .*\n|\/\/.*\n|\s)*IpcHandler\s*\{/.test(c.t)); // a handler in a file of its own: who uses it adds to it
for (const c of code) if (c.name.endsWith(".qml")) for (const m of c.t.matchAll(new RegExp(`\\b(IpcHandler${handlers.map(h => "|" + h.name.replace(".qml", "")).join("")})\\s*\\{`, "g"))) {
    const b = body(c.t, m.index + m[0].length) + (handlers.find(h => h.name === m[1] + ".qml")?.t ?? ""), t = /target:\s*"([^"]+)"/.exec(b)?.[1];
    for (const f of b.matchAll(/function (\w+)/g)) if (t) put(ipc, `${shellOf(c.f)} ${t}`, f[1]);
}
const CALL = /(?:-c["', ]+|-p["', ]+[^"' ]*)(nexus|spotlight|mission)["', ]+(?:[\w-]+["', ]+){0,3}?ipc["', ]+(?:[-\w]+["', ]+)*?call["', ]+([\w.]+)["', ]+([\w.]+)/g;
let calls = 0;
none("IPC: no such target or function", code.flatMap(c => [...c.t.matchAll(CALL)].filter(m => (calls++, !ipc[`${m[1]} ${m[2]}`]?.has(m[3]) && !/^(\.\.\.|args|fn|\$)/.test(m[3]))).map(m => `${m[1]} ${m[2]} ${m[3]} (${c.name})`)));
ok("IPC: calls were found", calls > 40);

// ---- global shortcuts
const shortcuts = new Set(code.filter(c => c.name.endsWith(".qml")).flatMap(c => [...c.t.matchAll(/GlobalShortcut\s*\{/g)].map(m => body(c.t, m.index + m[0].length))
    .map(b => `${/appid:\s*"([^"]+)"/.exec(b)?.[1] ?? "quickshell"}:${/name:\s*"([^"]+)"/.exec(b)?.[1]}`)));
const pressed = code.flatMap(c => [...c.t.matchAll(/\bglobal\b[^\n]{0,12}?["', (]((?:quickshell|spotlight|mission):\w+)/g)].map(m => [m[1], c.name]));
ok("shortcuts were found", pressed.length > 30 && shortcuts.size > 40);
none("shortcut: pressed by a key or a script, but no program takes it", pressed.filter(([s]) => !shortcuts.has(s)).map(p => p.join(" in ")));

// ---- files named by their place
const files = [];
for (const c of code) {
    const own = shellOf(c.f), at = (root, m) => { if (!existsSync(`${root}/${m}`)) files.push(`${path.relative(HOME, path.join(root, m))} (${c.name})`); };
    for (const m of c.t.matchAll(/(?:\$\{?HOME\}?|~|%h|@HOME@|\$XDG_CONFIG_HOME(?=\/)|\$\{XDG_CONFIG_HOME\}|\bHOME \.\. "|\bhome \+ ")\/((?:\.config|\.local|quickshell|hypr|nexusos|matugen)\/[\w.\/+-]*\w)/g))
        at(HOME, m[1].replace(/^(?=(quickshell|hypr|nexusos|matugen)\/)/, `${C}/`));
    if (!own) continue;
    for (const m of c.t.matchAll(/shellPath\(["'`]([^"'`$]+)["'`]\)/g)) at(`${Q}/${own}`, m[1]);
    for (const m of c.t.matchAll(/\b(script|assets)sPath\}\/([\w.\/-]*\w)|\b(script|assets)Path\}\/([\w.\/-]*\w)/g)) at(`${Q}/${own}/${(m[1] ?? m[3]) === "assets" ? "assets" : "scripts"}`, m[2] ?? m[4]);
}
// made while the desktop runs, by the user or by the installer; or another program's
const LATER = /^\.local\/(state|share\/(nexus|recently-used|icons|themes|flatpak|nexusos|trash)\b)|^\.config\/(gtk|MangoHud|BraveSoftware|qt6ct|fastfetch|quickshell\/nexus-splash|nexusos\/(my|a11y-off|setups|spotlight\.json|desktop-names|theme\.json|config\.json|power|gestures)|hypr\/(custom\/\w+-ui|monitors|workspaces|hyprland\.conf))/;
but("file: named, but not there", files.filter(f => !LATER.test(f)), {
    ".local/bin/localsend": "the installer links it", ".local/bin/nexus-build-quickshell": "only on Ubuntu", ".local/lib/hypr": "compiled by the installer",
    ".local/bin/nexus-rdpd": "looked for first",
});
end(repo ? "" : " (programs, services and the installed config.json left out)");
