// node guide.test.mjs [quickshell folder [GUIDE.md]] : the guide names every shortcut, page of Settings, page of the
// Dashboard, setup, letter of Spotlight and widget there is, and none that is gone. Says what to add or take out.
import { readFileSync, readdirSync } from "node:fs";
import { spawnSync } from "node:child_process";
import path from "node:path";
import { Q, read, load, eq, end } from "./lib.mjs";
const C = path.resolve(Q, ".."), G = process.argv[3] ?? `${C}/nexusos/GUIDE.md`;
// one rule over many rows: counts once and lists the rows that break it
const none = (rule, wrong) => eq(rule, [...new Set(wrong)], []);
const both = (kind, there, told) => {
    eq(`${kind}: found in the source`, there.length > 0, true);
    none(`${kind}: missing in the guide`, there.filter(x => !told.includes(x)));
    none(`${kind}: in the guide, but gone from the desktop`, told.filter(x => !there.includes(x)));
    none(`${kind}: in the guide more than once`, told.filter((x, i) => told.indexOf(x) !== i));
};

const Book = load("nexus/modules/ii/guide/guide.js", "parse, plain, written, id, keyring, hasChord, NAMES, find");
const Actions = load("nexus/modules/ii/guide/actions.js", "LIST").LIST;
const md = readFileSync(G, "utf8"), chapters = Book.parse(md);
const topics = chapters.flatMap(c => c.topics.map(t => ({ ...t, chapter: c.title })));
const rows = topics.flatMap(t => t.blocks.filter(b => b.kind === "table").flatMap(b => b.rows));
const told = kind => rows.flatMap(r => r.marks[kind] ?? []);
// the first cell shows the same name as the remark behind it
const named = (kind, name) => none(`${kind}: another title than in the desktop`, rows.flatMap(r => (r.marks[kind] ?? []).map(x => [x, Book.plain(r.cells[0]).trim()]))
    .filter(([x, title]) => title !== name(x)).map(([x, title]) => `${title} is called ${name(x)}`));

// ---- shortcuts: the key files run in Lua with stand-ins for Hyprland; the user's own changes (settings-ui) are left out
const LUA = String.raw`
local C, binds, submap, late = arg[1], {}, "", false
debug.sethook(function() late = true; error("a loop without an end", 0) end, "", 2e7)
package.path = C .. "/hypr/?.lua;" .. C .. "/hypr/?/init.lua"
local any = setmetatable({}, {})
local mt = getmetatable(any)
mt.__index = function(_, k) if type(k) == "number" then return nil end return any end; mt.__call = function() return any end; mt.__concat = function() return "" end
mt.__len = function() return 0 end; mt.__lt = function() return false end; mt.__le = function() return false end
for _, k in ipairs({ "add", "sub", "mul", "div", "mod", "unm", "idiv" }) do mt["__" .. k] = function() return 0 end end
local function norm(k) local m, last = {}, nil
    for q in tostring(k):gmatch("[^+]+") do local p = q:match("^%s*(.-)%s*$"); if last then m[#m + 1] = last:upper():gsub("CONTROL", "CTRL") end; last = p end
    table.sort(m); m[#m + 1] = last:lower(); return table.concat(m, " + ") end
hl = setmetatable({
    bind = function(k, _, o) binds[#binds + 1] = { norm(k), submap, type(o) == "table" and o.description or "", type(o) == "table" and (o.submap_universal and "all" or "") or "" } end,
    unbind = function(k) k = norm(k); for i = #binds, 1, -1 do if binds[i][1] == k and binds[i][2] == submap then table.remove(binds, i) end end end,
    define_submap = function(name, a, b) local was = submap; submap = name; pcall(type(a) == "function" and a or b); submap = was end,
}, { __index = function() return any end })
local open = io.open
io.open = function(f, m) if m and m:match("[wa+]") then return nil end return open(f, m) end
io.popen = function() return { read = function() return "" end, lines = function() return function() end end, close = function() return true end } end
os.execute = function() return nil end; os.rename = function() end; os.remove = function() end; print = function() end
package.preload["custom.settings-ui"] = function() return {} end
local req = require
require = function(m) local r, v = pcall(req, m); if late then error("a loop without an end in " .. m, 0) end; if r then return v end; io.stderr:write(m, ": ", tostring(v):match("^[^\n]*"), "\n"); return any end
local home = os.getenv; os.getenv = function(k) if k == "HOME" then return C:gsub("/%.config/?$", "") .. "" end return home(k) end
HOME = os.getenv("HOME")
for _, m in ipairs({ "hyprland.variables", "custom.variables", "hyprland.keybinds", "custom.general", "custom.rules", "custom.keybinds" }) do require(m) end
for _, b in ipairs(binds) do io.write(table.concat(b, "\t"), "\n") end
`;
const lua = ["lua", "lua5.5", "lua5.4", "lua5.3"].find(l => !spawnSync(l, ["-v"]).error);
const ran = !lua ? { status: 0, stdout: "" } : spawnSync(lua, ["-", C], { input: LUA, encoding: "utf8", timeout: 10000 });
eq("the key files run", ran.status === 0 ? "" : ran.stderr.trim() || "stopped after 10 s", "");
const MASK = { SUPER: 64, CTRL: 4, ALT: 8, SHIFT: 1 };
const binds = (ran.stdout ?? "").split("\n").filter(l => l).map(l => {
    const [keys, submap, description, all] = l.split("\t"), p = keys.split(" + "), key = p.pop();
    const code = /^code:(\d+)$/.exec(key);
    return { key: code ? "" : key, keycode: code ? Number(code[1]) : 0, modmask: p.reduce((a, m) => a | (MASK[m] ?? 0), 0), submap, description, submap_universal: String(all === "all") };
});
if (process.env.SHOW_BINDS) console.log(ran.stderr + JSON.stringify(binds.filter(b => b.description), null, 1));
// there only with the program behind them
const OPTIONAL = [/^App: Office software$/, /^Utilities: Generate AI summary/];
const bindNames = told("bind").flatMap(d => {
    const m = /^(.*) ([#*])$/.exec(d);
    if (!m) return [d];
    return m[2] === "#" ? Array.from({ length: 10 }, (_, i) => `${m[1]} ${i + 1}`) : ["Left", "Right", "Up", "Down"].map(x => `${m[1]} ${x}`);
});
const live = [...new Set(binds.filter(b => b.submap === "" && b.description && !OPTIONAL.some(o => o.test(b.description))).map(b => b.description.trim()))];
const ring = Book.keyring(chapters, binds), keyed = rows.filter(r => r.marks.bind);
if (lua) {
    both("shortcut", live, bindNames);
    none("shortcut: in the guide, but not set any more", told("chord").filter(c => !Book.hasChord(binds, c)));
    // the keys that are written (GitHub shows them) are the standard ones
    none("shortcut: the guide writes another key", keyed.flatMap(r => { const now = ring.row(r.marks, r.cells[0]);
        return !now.length ? [] : r.cells[0].filter(s => s.t === "key" && !now.some(k => Book.id(k) === Book.id(Book.written(s.s))))
            .map(s => `${r.marks.bind.join("; ")}: ${s.s}, the key is ${now.map(k => k.join("+")).join(" or ")}`); }));
}
// ---- the labels under the buttons of a title bar name their shortcut by its description
if (lua) {
    const does = [...read("nexus/services/WindowKeys.qml").matchAll(/^ +(minimize|maximize|restore|close): (\[.*\]),?$/gm)].map(m => [m[1], JSON.parse(m[2])]);
    eq("title bar: the four buttons", does.map(d => d[0]), ["minimize", "maximize", "restore", "close"]);
    none("title bar: a button without its shortcut", does.filter(([, d]) => !d.some(x => live.includes(x))).map(d => d[0]));
}
none("shortcut: no sentence", rows.filter(r => (r.marks.bind || r.marks.chord) && Book.plain(r.cells[1] ?? []).length <= 14).map(r => Book.plain(r.cells[0])));

// ---- pages of Settings
const pages = [...read("nexus/modules/settings/SettingsPages.qml").matchAll(/^\s*\{ name: "([^"]+)", icon:.*(?:section|component|hidden)/gm)].map(m => m[1]);
both("Settings page", pages, told("page")); named("page", x => x);
none("Settings page: named in a sentence, but gone", [...md.replace(/<!--[\s\S]*?-->/g, "").matchAll(/Settings › ([^*]+)\*\*/g)].map(m => m[1].trim()).filter(x => !pages.includes(x)));
// ---- pages of the Dashboard
const tabs = JSON.parse(/readonly property var tabs: (\[[^\]]*\])/.exec(read("nexus/services/dashboard/Dashboard.qml"))?.[1] ?? "[]");
const tabNames = Object.fromEntries([...read("nexus/modules/ii/bar/DashboardPanel.qml").matchAll(/^\s*(\w+): \{ icon: "\w+", name: Translation\.tr\("([^"]+)"\)/gm)].map(m => [m[1], m[2]]));
both("Dashboard page", tabs, told("tab")); named("tab", x => tabNames[x]);
// ---- setups
const setups = ["NexusOS", ...JSON.parse(read("nexus/setups/list.json")).map(s => JSON.parse(read(`nexus/setups/${s.id ?? s}/setup.json`)).name)];
both("setup", setups, told("setup")); named("setup", x => x);
// ---- letters of Spotlight
const spot = read("spotlight/shell.qml"), pre = /const m = \/\^\(([a-z|]+)\)\\s.*?\/\^\(\[([^\]]+)\]\)/.exec(spot);
both("Spotlight prefix", pre ? [...pre[1].split("|"), ...pre[2]] : [], told("prefix")); named("prefix", x => x);
// ---- widgets
const reg = [...read("nexus/modules/ii/background/widgets/WidgetRegistry.qml").matchAll(/\{ id: "(\w+)", name: Translation\.tr\("([^"]+)"\), icon: "\w+", category:/g)];
both("widget", reg.map(m => m[1]), told("widget")); named("widget", x => reg.find(m => m[1] === x)?.[2]);
// ---- buttons
const used = topics.flatMap(t => t.tries);
none("button: not in actions.js", used.filter(x => !Object.hasOwn(Actions, x)));
none("button: in actions.js, but not in the guide", Object.keys(Actions).filter(x => !used.includes(x)));
const shells = ["nexus", "spotlight"].map(d => readdirSync(`${Q}/${d}`, { recursive: true }).filter(f => f.endsWith(".qml")).map(f => read(`${d}/${f}`)).join("\n"));
none("button: opens something that does not exist", Object.entries(Actions).filter(([, a]) => (a.page && !pages.includes(a.page)) || (a.tab && !tabs.includes(a.tab))
    || (a.shortcut && !shells[a.shortcut.startsWith("spotlight:") ? 1 : 0].includes(`name: "${a.shortcut.split(":")[1]}"`))).map(([id, a]) => `${id}: ${a.page ?? a.tab ?? a.shortcut}`));
none("chapter: no sign or no text", chapters.filter(c => c.icon === "article" || !c.topics.some(t => t.blocks.length)).map(c => c.title));
none("line with keys: more than one `", md.split("\n").filter(l => /<kbd>/.test(l) && (l.replace(/`[^`]+`/g, "").match(/`/g) ?? []).length > 1).map(l => l.trim().slice(0, 60)));
end(lua ? "" : " (the shortcuts left out, Lua is not installed)");
