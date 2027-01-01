// node shell-strings.test.mjs [quickshell folder] : no value from outside inside a command line or Lua code.
// Window titles, file names, songs, networks and fonts can hold quotes, $( ) and new lines. In `sh -c` they go in as arguments ("$1"),
// in Lua through luaValue() or luaText(). Every ${value} in such a string must be escaped, or stand in FINE below with the reason.
import { readFileSync, readdirSync, existsSync } from "node:fs";
import path from "node:path";
import { Q, ok, end } from "./lib.mjs";

// Values that nobody else can choose. A new one belongs here only when that is true for it too; text from outside never does.
const FINE = {
    "*": ["HOME", "Sun.tzCommand", "Config.options.apps.bluetooth", "Config.options.apps.network", "Config.options.apps.networkEthernet"], // a command of our own; command lines of the settings
    "* Lua": ["addr", "a", "at", "a.addr", "it.addr", "c.address", "front.addr", "app.modelData",                          // Hyprland's own window addresses (0x...)
        "id", "ws", "it.ws", "wsId", "activeWs", "where", "cell.ws", "r.x", "r.y", "r.w", "r.h", "s.x", "s.y", "s.w", "s.h", "p.x", "p.y"], // numbers
    "mission/shell.qml": ["fn", "when", "body", "mon?.name", "mon.name", "to", "from", "old", "b", "newId(old)", "newId(nb)", "newId(act === id ? nb : act)", "wsMon[id]", "wsMon[to]", // desktops, screens
        'remaining.map(o => `[${o}] = ${newId(o)}`).join(", ")', 'list.join(", ")', "mv(c.address, newId(nb))", "mv(c.address, nw)", "mv(c.address, a)", `mv(c.address, '"special:nx-swap"')`, "mv(c.address, b)", "keep(a, b)", "keep(b, a)",
        "kind", "arg", "String(arg)", 'dropLua(addr, kind, arg).replace(/\\n\\s*/g, " ")'],
    "mission/snap/SnapOverlay.qml": ["Object.keys(snapped).join()", "extra", "c.size[0]", "c.size[1]"],
    "nexus/modules/common/models/gCloud/GCloudTranslate.qml": ["GoogleCloud.token", "GoogleCloud.projectId"],              // the user's own key file
    "nexus/modules/common/models/gCloud/GCloudVision.qml": ["GoogleCloud.token", "GoogleCloud.projectId"],
    "nexus/modules/common/utils/ScreenshotAction.qml": ['annotationCommand.split(" ")[0]', "uploadAndGetUrl(screenshotPath)", "Config.options.search.imageSearch.imageSearchEngineBaseUrl"],
    "nexus/modules/ii/bar/Workspaces.qml": ["wsModel.getWorkspaceIdAt(hoverIndex)"],
    "nexus/modules/ii/dock/Dock.qml": ["root.activeWsSelector()", "root.inReach(addr)", "root.inReach(front.addr)", "root.addressOf(t)"],
    "nexus/modules/ii/guide/Guide.qml": ["a.shortcut", "a.event"],                                                       // the list of the guide itself
    "nexus/modules/ii/apps/AppsWindow.qml": ['root.title.replace(/[^A-Za-z0-9 ]/g, ".")'],
    "nexus/modules/ii/openWith/OpenWithWindow.qml": ['root.title.replace(/[^A-Za-z0-9 ]/g, ".")'],
    "nexus/modules/ii/regionSelector/RegionSelection.qml": ['Qt.formatDateTime(new Date(Date.now() + wait * 1000), "yyyy-MM-dd_HH.mm.ss")'],
    "nexus/modules/ii/screenTranslator/ScreenTextOverlay.qml": ["root.screenshotPath", "ti.unscaledWidth", "ti.unscaledHeight", "ti.unscaledX", "ti.unscaledY", "lock", "root.textColorDetectionScriptPath"].map(v => `StringUtils.shellSingleQuoteEscape(${v})`) // our own picture and files
        .concat(["Math.max(...xs) - left", "Math.max(...ys) - top", "left", "top"].map(v => `Math.round(${v})`)), // numbers
    "nexus/modules/ii/sidebarLeft/AiChat.qml": ["Cliphist.cliphistBinary"],
    "nexus/modules/settings/ThemeConfig.qml": ["args"],                                                                  // names of the palettes, a colour
    "nexus/services/Ai.qml": ['`${Directories.scriptPath}/ai/show-installed-ollama-models.sh`.replace(/file:\\/\\//, "")'],
    "nexus/services/HyprSettings.qml": ["on", "size", "$2", "$t", /* a number; $t is ready for sed */ 'root.liveKeys.map(k => `"${k}"`).join(",")'],
    "nexus/modules/ii/overlay/fpsLimiter/FpsLimiterContent.qml": ["$1"], "nexus/services/media/AudioLevels.qml": ["$src"],   // a number; a file the user writes
    "nexus/services/media/MediaIsland.qml": ['root.appCandidates.map(a => a.bin).join(" ")'],
    "nexus/setups/shapes/parts/BarRow.qml": ["model.activeWorkspace"],
    "nexus/welcome.qml": ["args"],
    "spotlight/shell.qml": ["Zones.FIND", "c.sh", "$1", 'usr.join(" ")'],                                                      // the list of commands, services
    // scripts: names of variables
    ".local/bin/nexus-font-apply": ["LT", "LM", "SIZE", "line"],                                                                 // LT, LM: in_lua; line: in_sed
    ".local/bin/nexus-do": ["3"], ".local/bin/nexus-keep": ["B", "E"], ".local/bin/nexus-lint": ["ROOT"], ".local/bin/nexus-lock": ["keys", "lua"], ".local/bin/nexus-paste-plain": ["mods"],
    ".local/bin/nexus-pkg": ["AFTER"], ".local/bin/nexus-printer": ["k", "before", "get", "after"], ".local/bin/nexus-qs-keeper": ["cmd"], ".local/bin/nexus-qs-watchdog": ["RUN"], ".local/bin/nexus-smoke": ["1", "XDG_RUNTIME_DIR"],
    ".local/bin/nexus-session": ['w["ws"]', "sel", "box", "ww", "hh", 'mon["x"] + x', 'mon["y"] + y'], ".local/bin/nexus-update": ["v"],
    ".config/nexusos/theme/apply-style.sh": ["LUA"],
    ".config/quickshell/nexus/scripts/colors/applycolor.sh": ["term_alpha"], ".config/quickshell/nexus/scripts/colors/hypr_live_colors.sh": ["LUA", "1"],
    ".config/quickshell/nexus/scripts/colors/code/material-code-set-color.sh": ["new_color"],
    ".config/quickshell/nexus/scripts/colors/switchwall.sh": ["inh"], ".config/quickshell/nexus/scripts/hyprland/effects.sh": ["1", "2"],
    ".config/quickshell/nexus/scripts/session/leave.sh": ["1", "address"], ".config/quickshell/nexus/scripts/settings/open.sh": ["pid"],
    ".config/quickshell/nexus/scripts/setups/looks.py": ["workspace"],
};
// folders and scripts of our own
const OWN = /^(Directories\.\w+|FileUtils\.trimFileProtocol\((Directories\.\w+|`\$\{Directories\.\w+\}[\w\/.-]*`)\)|Quickshell\.(shellPath|env)\("[\w\/.-]+"\))$/;
const no = [];
let seen = 0;

function lex(src) {
    const T = []; let i = 0;
    function skipString(q) { i++; while (i < src.length && src[i] !== q) i += src[i] === "\\" ? 2 : 1; i++; }
    function template() {
        const at = i, parts = []; let raw = ""; i++;
        while (i < src.length && src[i] !== "`") {
            if (src[i] === "\\") { raw += src.slice(i, i + 2); i += 2; continue; }
            if (src[i] !== "$" || src[i + 1] !== "{") { raw += src[i++]; continue; }
            parts.push(raw); raw = ""; i += 2;
            const from = i; let depth = 1;
            while (i < src.length) {
                const c = src[i];
                if (c === "`") { template(); continue; }
                if (c === '"' || c === "'") { skipString(c); continue; }
                if (c === "{") depth++;
                if (c === "}" && --depth === 0) break;
                i++;
            }
            parts.push({ code: src.slice(from, i++) });
        }
        i++; parts.push(raw);
        return { t: "text", parts, at, end: i };
    }
    while (i < src.length) {
        const c = src[i], two = src.slice(i, i + 2), before = T.at(-1)?.v;
        if (/\s/.test(c)) i++;
        else if (two === "//") { while (i < src.length && src[i] !== "\n") i++; }
        else if (two === "/*") { const e = src.indexOf("*/", i + 2); i = e < 0 ? src.length : e + 2; }
        else if (c === "`") T.push(template());
        else if (c === '"' || c === "'") { const at = i; skipString(c); T.push({ t: "text", parts: [src.slice(at + 1, i - 1)], at, end: i }); }
        else if (c === "/" && (T.length === 0 || /^([(,=:[!&|?{};+~<>]|=>|return|&&|\|\||[=!]==?)$/.test(before ?? ""))) {
            const at = i++; let set = false;
            while (i < src.length && (src[i] !== "/" || set) && src[i] !== "\n") { if (src[i] === "\\") i++; else if (src[i] === "[") set = true; else if (src[i] === "]") set = false; i++; }
            i++; while (/[a-z]/.test(src[i] ?? "")) i++;
            T.push({ t: "regex", at, end: i });
        } else {
            const v = /^(?:[A-Za-z_$][\w$]*(?:\??\.[A-Za-z_$][\w$]*)*|\d[\w.]*|=>|&&|\|\||\?\?|\+=|[=!]==?|[^])/.exec(src.slice(i, i + 300))[0];
            T.push({ t: /^[A-Za-z_$]/.test(v) ? "name" : /^\d/.test(v) ? "number" : "sign", v, at: i, end: i += v.length });
        }
    }
    return T;
}

const opens = v => v === "(" || v === "[" || v === "{", closes = v => v === ")" || v === "]" || v === "}";
// where the value that starts at token k ends: at a comma, a semicolon, the closing bracket, or the end of its line
function until(T, k, src, line) {
    let depth = 0, e = k;
    for (; e < T.length; e++) {
        const v = T[e].t === "sign" ? T[e].v : "";
        if (closes(v) && depth-- === 0) break;
        if (depth === 0 && (v === "," || v === ";")) break;
        if (line && depth === 0 && e > k && src.slice(T[e - 1].end, T[e].at).includes("\n") && !/^([+?:.]|&&|\|\||\?\?)$/.test(v) && !/^([+?:=]|&&|\|\||\?\?|=>)$/.test(T[e - 1].v ?? "")) break;
        if (opens(v)) depth++;
    }
    return e;
}

function file(name, src) {
    const T = lex(src), text = t => t?.t === "text" && t.parts.length === 1 ? t.parts[0] : null;
    const fine = new Set([...FINE["*"], ...FINE[name] ?? []]), fineLua = new Set(FINE["* Lua"]), told = new Set(), open = new Set();
    // the { } each token stands in, to find the declaration that a name means there
    const inside = [], up = new Map([[-1, null]]);
    let box = -1;
    T.forEach((t, k) => { if (t.v === "}") box = up.get(box) ?? -1; inside[k] = box; if (t.v === "{") { up.set(k, box); box = k; } });
    const within = (b, outer) => { for (; b !== null && b !== undefined; b = up.get(b)) if (b === outer) return true; return false; };
    function given(n, at) { // where the values of a name start: its declaration and every later = and += in the same { }
        const own = /^(root|page)\./.test(n), short = n.replace(/^(root|page)\./, "");
        const made = T.flatMap((t, k) => t.v === short && (/^(const|let|var)$/.test(T[k - 1]?.v ?? "") && !own || T[k - 2]?.v === "property" || T[k - 5]?.v === "property" && T[k - 4]?.v === "list") && (own || within(inside[at], inside[k])) ? [k] : []);
        const best = made.sort((x, y) => y - x).find(k => within(inside[at], inside[k])) ?? made[0];
        if (best === undefined) return [];
        return T.flatMap((t, k) => k >= best && (t.v === short || t.v === n) && within(inside[k], inside[best]) && (/^\+?=$/.test(T[k + 1]?.v ?? "") || k === best && T[k + 1]?.v === ":") ? [k + 2] : []);
    }
    const shut = (list, k) => { let d = 0; for (let x = k; x < list.length; x++) { if (list[x].t !== "sign") continue; if (opens(list[x].v)) d++; else if (closes(list[x].v) && --d === 0) return x; } return -1; };
    function value(list, kind, code, at, before = "", after = "") { // tokens of an expression whose text ends up in the command
        const parts = []; let depth = 0, from = 0, turn = 0; // a ? b : c gives b or c, a + b gives both
        for (let x = 0; x <= list.length; x++) {
            const v = list[x]?.t === "sign" ? list[x].v : "";
            if (x === list.length || depth === 0 && /^([+?:]|\?\?|\|\||&&)$/.test(v)) {
                if (v === "?") parts.length = turn; else parts.push(list.slice(from, x));
                if (v === ":") turn = parts.length;
                from = x + 1;
            }
            if (opens(v)) depth++; else if (closes(v)) depth--;
        }
        for (const p of parts) {
            if (p.length === 0 || p.every(t => t.t === "number" || t.v === "-")) continue;
            if (p.length === 1 && p[0].t === "text") { strings(p[0], kind, at); continue; }
            const all = shut(p, 0) === p.length - 1, call = p[0].t === "name" && p[1]?.v === "(" && shut(p, 1) === p.length - 1 ? p[0].v.split(".").at(-1) : "";
            if (p[0].v === "(" && all) { value(p.slice(1, -1), kind, code, at, before, after); continue; }
            const e = p[0].v === "[" ? shut(p, 0) : -1;
            if (e > 0 && (all || text(p.at(-2)) !== null && p.slice(e + 1, -2).map(t => t.v).join("") === ".join(")) { // [a, b].join("; ")
                for (let x = 1; x < e;) { const y = until(p, x, code); value(p.slice(x, y), kind, code, at); x = y + 1; }
                continue;
            }
            if (/^(parseInt|Number|round)$/.test(call)) continue;
            // luaText(x) and '${shellSingleQuoteEscape(x)}' may hold anything; what a ...Lua() function returns is looked at where it is written
            if (kind === "lua" ? /^lua(Value|Text|String)$|Lua$/.test(call) : call === "shellSingleQuoteEscape" ? before.endsWith("'") && after.startsWith("'") : /^(q|shq)$/.test(call) && !/["']$/.test(before)) continue;
            const say = code.slice(p[0].at, p.at(-1).end).replace(/\s+/g, " ");
            if (fine.has(say) || kind === "lua" && fineLua.has(say) || OWN.test(say)) continue;
            const starts = p.length === 1 && p[0].t === "name" ? given(say, at) : [];
            if (starts.length) {
                if (!open.has(starts[0] + kind)) { open.add(starts[0] + kind); for (const g of starts) value(T.slice(g, until(T, g, src, true)), kind, src, g, before, after); }
                continue;
            }
            if (!told.has(say)) { told.add(say); no.push(`${name}: ${kind === "lua" ? "Lua code" : "a shell command"} takes ${say} as it is`); }
        }
    }
    function strings(t, kind, at) {
        t.parts.forEach((p, x) => { if (p.code !== undefined) value(lex(p.code), kind, p.code, at, t.parts[x - 1], t.parts[x + 1]); });
    }
    T.forEach((t, k) => {
        let from = 0, kind = "sh";
        if (/^-[a-z]*c$/.test(text(t) ?? "") && T[k + 1]?.v === "," && /(^|\/)(ba|z|da)?sh$/.test(text(T[k - 2]) ?? "")) from = k + 2;
        else if (/^(eval|dispatch)$/.test(text(t) ?? "") && T[k + 1]?.v === "," && /hyprctl$/.test(text(T[k - 2]) ?? "")) { from = k + 2; kind = "lua"; }
        else if (/(^|\.)(Hyprland\.dispatch|hyprLua)$/.test(t.v ?? "") && T[k + 1]?.v === "(" && T[k - 1]?.v !== "function") { from = k + 2; kind = "lua"; }
        else if (t.t === "text" && t.parts.length > 1 && /\bhl\.[a-z]|\bNX[A-Z]*[.(]/.test(t.parts.filter(p => p.code === undefined).join(" "))) strings(t, "lua", k); // Lua that is put together first
        if (!from) return;
        const list = T.slice(from, until(T, from, src)); seen++;
        value(list, kind, src, k);
        // the command itself, as the shell gets it: a sed program in it may not take "$1" either
        if (kind === "sh") shell(list.filter(t => t.t === "text").map(t => t.parts.filter(p => p.code === undefined).join("X")).join("").replace(/\\n/g, "\n").replace(/\\([^n])/g, "$1"),
            (what, v) => { if (what === "a sed program" && !fine.has("$" + v) && !told.has("sed" + v)) { told.add("sed" + v); no.push(`${name}: ${what} takes $${v} as it is`); } });
    });
}
for (const f of readdirSync(Q, { recursive: true }).filter(f => /\.(qml|js)$/.test(f) && !f.split(path.sep).includes(".git")).sort()) file(f, readFileSync(`${Q}/${f}`, "utf8"));
// ---- scripts: hyprctl eval/dispatch "...$x...", sh -c "...$x...", a sed program with $x (GNU sed can run commands), eval, and the same in Python
function script(name, src) {
    const fine = new Set([...FINE["*"], ...FINE[name] ?? []]), told = new Set();
    const tell = (what, v) => { if (!fine.has(v) && !(/^(Lua|a command)/.test(what) && FINE["* Lua"].includes(v)) && !told.has(what + v)) { told.add(what + v); no.push(`${name}: ${what} takes ${v} as it is`); } };
    if (/^#!.*python/.test(src)) {
        for (const m of src.matchAll(/"(?:eval|dispatch|-l?c)",\s*f("""|"|')([\s\S]*?[^\\])\1/g)) {
            seen++;
            for (const v of m[2].replace(/\{\{|\}\}/g, "").matchAll(/\{([^{}]+)\}/g)) if (!/^lua_str\(/.test(v[1])) tell("a command", v[1]);
        }
        for (const m of src.matchAll(/shell=True|os\.(?:system|popen)\(/g)) tell("a shell command", m[0]);
        return;
    }
    if (!/^#!.*\b(ba)?sh\b/.test(src)) return;
    shell(src.replace(/(^|\s)#.*$/gm, m => " ".repeat(m.length)), tell);
}
function shell(lines, tell) {
    function word(i) { // one word of the shell from i on: its text and the values that are put in
        let text = "", put = [];
        const dollar = () => {
            const m = /^\$(?:\{[#!]?(\w+|[@*#?])[^}]*\}|(\w+|[@*#?$!])|\((\w+) )/.exec(lines.slice(i, i + 200));
            if (!m) { text += lines[i++]; return; }
            if (m[3] === undefined) { put.push(m[1] ?? m[2]); i += m[0].length; return; }
            if (!/^in_(sed|lua)$/.test(m[3])) put.push(`$(${m[3]} ...)`);
            for (let d = 0; i < lines.length;) { const c = lines[i++]; if (c === "(") d++; if (c === ")" && --d === 0) break; }
        };
        while (i < lines.length && !/[\s|;)&<>]/.test(lines[i])) {
            if (lines[i] === "\\") { text += lines[i + 1]; i += 2; }
            else if (lines[i] === "'") { const e = lines.indexOf("'", i + 1); text += lines.slice(i + 1, e); i = e + 1; }
            else if (lines[i] === '"') {
                for (i++; i < lines.length && lines[i] !== '"';) if (lines[i] === "\\") { text += lines[i + 1]; i += 2; } else if (lines[i] === "$") dollar(); else text += lines[i++];
                i++;
            } else if (lines[i] === "$") dollar(); else text += lines[i++];
        }
        return { text, put, end: i };
    }
    for (const m of lines.matchAll(/hyprctl (?:eval|dispatch) +|\b(?:ba|z)?sh -l?c +/g)) { seen++; const w = word(m.index + m[0].length); for (const v of w.put) tell(m[0].startsWith("hyprctl") ? "Lua code" : "a shell command", v); }
    for (const m of lines.matchAll(/(?:^|[\s(|])sed +/g))
        for (let i = m.index + m[0].length; i < lines.length;) {
            const w = word(i);
            if (w.end === i) break;
            if (/^(s[^\w\s]|\/.*\/[a-z]?$|\d+,|\$)/.test(w.text)) for (const v of w.put) tell("a sed program", v);
            for (i = w.end; lines[i] === " "; i++);
        }
}
const home = path.join(Q, "../.."), scripts = [".local/bin", ".config/hypr", ".config/nexusos", ".config/quickshell"];
for (const d of scripts.filter(d => existsSync(`${home}/${d}`)))
    for (const f of readdirSync(`${home}/${d}`, { recursive: true, withFileTypes: true }).filter(f => f.isFile() && !/\.(qml|js|mjs|md|json|png|svg|jpg)$/.test(f.name))) {
        const p = path.join(f.parentPath, f.name);
        if (/\/(\.git|tests|node_modules|\.venv|backup-[^/]*)\/|\/nexus-test[^/]*$/.test(p)) continue; // nexus-test...: starts what the caller writes
        const src = readFileSync(p, "utf8");
        if (src.startsWith("#!")) script(path.relative(home, p), src);
    }
ok("commands found", seen > 200);
for (const n of no) ok(n, false);
end();
