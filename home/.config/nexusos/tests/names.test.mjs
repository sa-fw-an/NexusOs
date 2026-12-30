// Everything that can be clicked and shows only an icon needs a name for the screen reader.
import { library, walk } from "./qml.mjs";
import { Q, ok, eq, end } from "./lib.mjs";
const L = library(Q);
const PRESS = /^(onClicked|onPressed|onReleased|onDoubleClicked|onPressAndHold|onTapped)$/;
const BUTTON = new Set(["Button", "RoundButton", "ToolButton", "AbstractButton", "TabButton", "CheckBox", "Switch", "RadioButton", "ItemDelegate", "MenuItem"]);
const TEXT = new Set(["Text", "TextInput", "TextField", "TextArea", "TextEdit", "Label"]);
const PICTURE = new Set(["Image", "IconImage", "Shape", "Canvas", "Icon", "AnimatedImage", "Rectangle"]);
const HAS = c => "Accessible.name" in c.props || "Accessible.ignored" in c.props;
const nothing = v => /^(\(?\w*\)?\s*=>\s*)?\{?\s*(\w+\.accepted\s*=\s*(true|false);?\s*)?\}?$/.test(v.trim());
const isIcon = o => L.chain(o).list.some(c => /(^|\.)(MaterialSymbol|Symbol|Icon|CustomIcon|AppIcon|Glyph)$/.test(c.type)) || /iconMaterial|font\.icon|Material Symbols/.test(all(o, "font.family") ?? "");
function all(o, prop) { for (const c of L.chain(o).list) if (prop in c.props) return c.props[prop]; }
const empty = v => /^(""|''|undefined|null)$/.test((v ?? '""').replace(/\s+\/\/.*$/, "").trim());

const memo = new Map();
function shows(o, depth = 0) { // what is drawn in it: { text, icon }
    if (memo.has(o)) return memo.get(o);
    const r = { text: false, icon: false }; memo.set(o, r);
    if (depth > 12) return r;
    const { list, builtin } = L.chain(o);
    if (isIcon(o)) { r.icon = true; return r; }
    if (builtin === "ToolTip" || builtin === "Popup" || /ToolTip$/.test(o.type)) return r;
    if (TEXT.has(builtin)) { r.text = true; return r; }
    if (PICTURE.has(builtin) && builtin !== "Rectangle") r.icon = true;
    for (const c of list) for (const k of c.kids) { const s = shows(k, depth + 1); r.text ||= s.text; r.icon ||= s.icon; }
    return r;
}

// is the name really there? "root.text" counts when somebody between here and the base fills `text`, and when it is not the name of a glyph
function named(o) {
    const { list } = L.chain(o);
    const at = list.findIndex(c => "Accessible.name" in c.props || c.props["Accessible.ignored"] === "true");
    if (at < 0) return false;
    if (list[at].props["Accessible.ignored"] === "true") return true;
    const v = list[at].props["Accessible.name"], id = list[at].id;
    if (/(["'`])(?:(?!\1).)*[A-Za-z0-9](?:(?!\1).)*\1/.test(v)) return true;
    const used = [...v.matchAll(/(?:\b(\w+)\.)?\b([a-z]\w*)\b(?!\s*[(.])/g)].filter(m => !m[1] || m[1] === id).map(m => m[2]).filter(p => list.some(c => c.declared.includes(p)) || ["text", "title", "placeholderText"].includes(p));
    if (/Spoken\.row\(/.test(v)) for (let p = o; p; p = p.parent) if (L.chain(p).list.some(c => c.declared.includes("isSettingsRow"))) return true;
    if (used.includes("spokenTip") && list.some(c => c.kids.some(k => /ToolTip$/.test(k.type) && k.props.text && !empty(k.props.text)))) return true; // the tooltip tells it
    if (!used.length) return !/Spoken\./.test(v); // from data
    return used.some(p => {
        const from = list.findIndex(c => p in c.props); if (from < 0 || empty(list[from].props[p])) return list.some(c => c.type !== "" && c.props.required === p);
        return !glyph(list, p);
    });
}
function glyph(list, p) { // the same property is drawn as an icon
    for (const c of list) for (const k of walk(c)) if (k !== c && isIcon(k)) { const t = k.props.text ?? ""; if (c.id && new RegExp(`\\b${c.id}\\.${p}\\b`).test(t)) return true; }
    return false;
}

// every place where a component of ours is used
const users = new Map();
for (const [, t] of L.files) for (const root of [t.root, ...Object.values(t.inline)]) for (const o of walk(root)) {
    const d = /^[a-z]/.test(o.type) ? null : L.find(o.type, o.file); if (d) users.set(d.o, [...(users.get(d.o) ?? []), o]);
}
// The nearest one around `o` that says something. A component that leaves the name to its users is asked at each of them.
function silent(o, seen = new Set()) { // the places without a name
    if (seen.has(o)) return []; seen.add(o);
    let top = o;
    for (let p = o; p; p = p.parent) {
        top = p;
        if (p !== o && BUTTON.has(L.chain(p).builtin)) return silent(p, seen);
        if (!L.chain(p).list.some(HAS)) continue;
        if (named(p)) return [];
        if (p.parent) return [p];
    }
    const at = users.get(top) ?? [];
    return at.length ? at.flatMap(u => silent(u, seen)) : [o];
}

const found = new Map(); let areas = 0;
for (const [, t] of L.files) for (const root of [t.root, ...Object.values(t.inline)]) for (const o of walk(root)) {
    if (/^[a-z]/.test(o.type)) continue;
    const { list, builtin } = L.chain(o), button = BUTTON.has(builtin);
    if (!button) {
        if (!["MouseArea", "TapHandler"].includes(builtin) || /NoButton/.test(all(o, "acceptedButtons") ?? "")) continue;
        if (!list.some(c => Object.entries(c.props).some(([k, v]) => PRESS.test(k) && !nothing(v)))) continue;
    }
    areas++;
    let s = shows(o); if (!button && !s.text && !s.icon && o.parent && !/Window$/.test(o.parent.type)) s = shows(o.parent); // the area itself is empty: what lies beside it. In a window it is the ground, not a control
    if (!s.icon || s.text) continue;
    const at = silent(o); if (!at.length) continue;
    found.set(`${o.file}:${o.line} ${o.type}` + (at[0] === o ? "" : `, used in ${at[0].file}:${at[0].line}`), 1);
}
ok("finds the things that can be clicked", areas > 500);
eq("icon-only controls without a name", [...found.keys()].sort(), []);
end();
