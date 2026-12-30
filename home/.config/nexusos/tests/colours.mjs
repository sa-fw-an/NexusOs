// The colour roles of Appearance.qml, worked out from its own text for a palette: { m3, c, contrast }.
import { readFileSync } from "node:fs";
import { spawnSync } from "node:child_process";
import path from "node:path";
import { parse, walk } from "./qml.mjs";
import { Q, read } from "./lib.mjs";

const hex = s => { let h = s.slice(1); if (h.length === 3) h = [...h].map(x => x + x).join(""); const v = h.match(/../g).map(x => parseInt(x, 16) / 255); return h.length === 8 ? rgba(v[1], v[2], v[3], v[0]) : rgba(...v); };
const names = { black: "#000000", white: "#ffffff", transparent: "#00000000" };
export const colour = x => typeof x === "string" ? hex(names[x] ?? x) : x;
function rgba(r, g, b, a = 1) {
    const q = v => Math.max(0, Math.min(1, Math.round(v * 65535) / 65535)), c = { r: q(r), g: q(g), b: q(b), a: q(a) };
    const hi = Math.max(c.r, c.g, c.b), lo = Math.min(c.r, c.g, c.b), d = hi - lo, l = (hi + lo) / 2;
    c.hslLightness = l; c.hslSaturation = d === 0 ? 0 : d / (1 - Math.abs(2 * l - 1));
    c.hslHue = d === 0 ? -1 : ((hi === c.r ? (c.g - c.b) / d + 6 : hi === c.g ? (c.b - c.r) / d + 2 : (c.r - c.g) / d + 4) % 6) / 6;
    c.toString = () => "#" + (c.a < 1 ? [c.a, c.r, c.g, c.b] : [c.r, c.g, c.b]).map(v => Math.round(v * 255).toString(16).padStart(2, "0")).join("");
    return c;
}
function hsla(h, s, l, a = 1) { h = ((h % 1) + 1) % 1; const f = n => { const k = (n + h * 12) % 12; return l - s * Math.min(l, 1 - l) * Math.max(-1, Math.min(k - 3, 9 - k, 1)); }; return rgba(f(0), f(8), f(4), a); }
function hsva(h, s, v, a = 1) { const f = n => { const k = (n + h * 6) % 6; return v - v * s * Math.max(0, Math.min(k, 4 - k, 1)); }; return rgba(f(5), f(3), f(1), a); }
export const over = (top, under) => { top = colour(top); under = colour(under); const a = top.a; return rgba(top.r * a + under.r * (1 - a), top.g * a + under.g * (1 - a), top.b * a + under.b * (1 - a)); };
const shade = (x, f) => { const c = colour(x), v = Math.max(c.r, c.g, c.b), s = v ? 1 - Math.min(c.r, c.g, c.b) / v : 0; return hsva(Math.max(0, c.hslHue), s, Math.min(1, v * f), c.a); };
export const Qt = { rgba, hsla, hsva, color: colour, alpha: (c, a) => { const x = colour(c); return rgba(x.r, x.g, x.b, x.a * a); }, tint: (b, t) => over(t, b), darker: (c, f = 2) => shade(c, 1 / f), lighter: (c, f = 1.5) => shade(c, f) };

// "function name(a: color, b = 1): real { ... }" of a QML file, as real functions with `scope` around them
export function functions(source, list, scope) {
    const out = {};
    for (const n of list) {
        const at = source.search(new RegExp(`function ${n}\\(`)); let i = source.indexOf("{", source.indexOf(")", at)), a = i, k = 0;
        do { if (source[i] === "{") k++; if (source[i] === "}") k--; i++; } while (k);
        const args = source.slice(source.indexOf("(", at) + 1, source.indexOf(")", at)).split(",").map(s => s.replace(/:\s*[\w<>]+/, "")).join(",");
        out[n] = new Function("scope", `with (scope) { return function (${args}) ${source.slice(a, i)} }`)(scope);
    }
    return out;
}

const file = "nexus/modules/common/Appearance.qml", text = read(file), tree = parse(text, file).root;
const group = n => [...walk(tree)].find(o => o.as === n);
const mixText = read("nexus/modules/common/functions/ColorUtils.qml");
export const ColorUtils = functions(mixText, ["mix", "transparentize", "applyAlpha", "clamp01", "solveOverlayColor", "over", "colorWithLightness", "adaptToAccent"], new Proxy({}, { has: (_, k) => k === "Qt" || (k in (ColorUtilsScope ?? {})), get: (_, k) => k === "Qt" ? Qt : ColorUtilsScope[k] }));
var ColorUtilsScope = ColorUtils;
const colorProps = group("colors").props, m3Props = group("m3colors").props;

export function appearance(roles, { highContrast = false, style = {} } = {}) {
    const m3 = {}; for (const k in m3Props) if (/^("|')#/.test(m3Props[k])) m3[k] = colour(m3Props[k].slice(1, -1));
    for (const k in roles) m3["m3" + k.replace(/_([a-z])/g, (_, x) => x.toUpperCase()).replace(/^./, x => x.toLowerCase())] = colour(roles[k]);
    m3.darkmode = m3.m3background.hslLightness < 0.5;
    const root = { m3colors: m3, highContrast, contentTransparency: 0, backgroundTransparency: 0, style: { glass: false, ink: false, flat: false, isDefault: true, cardOpacity: 1, borderRole: "hairline", shadow: "soft", ...style } };
    const Config = { options: { appearance: { extraBackgroundTint: true } } }, cache = {};
    const colors = new Proxy(cache, { has: (_, k) => k in colorProps, get(_, k) { if (k in cache) return cache[k]; if (!(k in colorProps)) return undefined;
        const v = new Function("scope", `with (scope) { return (${colorProps[k]}\n) }`)(scope); return cache[k] = typeof v === "string" ? colour(v) : v; } });
    root.colors = colors;
    const outer = { root, m3colors: m3, colors, Qt, ColorUtils, Config, Math };
    const scope = new Proxy(outer, { has: (t, k) => k in t || k in colorProps, get: (t, k) => k in t ? t[k] : k in colorProps ? colors[k] : undefined });
    Object.assign(root, functions(text, ["luminance", "contrast", "readableInk", "tint", "strongLines"], scope));
    if (highContrast) { root.strongLines(); for (const k in cache) delete cache[k]; }
    return { m3, c: colors, contrast: (a, b) => root.contrast(colour(a), colour(b)), root };
}

// every palette a user can choose: the presets as preset_theme.py makes them, and Material ones from pictures of many colours
export function palettes() {
    const dir = path.join(Q, "nexus/scripts/colors");
    const py = `import sys, json; sys.path.insert(0, sys.argv[1]); sys.dont_write_bytecode = True\nimport preset_theme as t\nprint(json.dumps([{"name": p["id"] + " " + m, "colors": t.roles(p, m)} for p in json.load(open(t.PRESETS))["presets"] if not p.get("material") for m in ("dark", "light")]))`;
    const r = spawnSync("python3", ["-c", py, dir], { encoding: "utf8" });
    if (r.status !== 0) throw new Error("preset_theme.py: " + r.stderr);
    return [...JSON.parse(r.stdout), ...JSON.parse(readFileSync(path.join(import.meta.dirname, "palettes.json"), "utf8"))];
}

// the colours a setup or widget file defines for itself, for one palette
export function look(f, A) {
    const o = parse(read(f), f).root, cache = {};
    const named = { Appearance: { m3colors: A.m3, colors: A.c, contrast: A.contrast, readableInk: A.root.readableInk, fontScale: 1, reduceMotion: false, font: { family: {}, pixelSize: {} } }, ColorUtils, Qt, Math };
    const fn = [...read(f).matchAll(/function (\w+)\(/g)].map(m => m[1]);
    const props = o.props, self = new Proxy(cache, { has: (_, k) => k in props, get(_, k) { if (k in cache) return cache[k]; if (!(k in props)) return undefined;
        const v = new Function("scope", `with (scope) { return (${props[k].startsWith("{") ? `(() => ${props[k]})()` : props[k]}\n) }`)(scope);
        return cache[k] = typeof v === "string" && /^#|^(white|black)$/.test(v) ? colour(v) : v; } });
    const outer = { ...named }; if (o.id) outer[o.id] = self;
    const scope = new Proxy(outer, { has: (t, k) => k in t || k in props, get: (t, k) => k in t ? t[k] : k in props ? self[k] : undefined });
    const made = functions(read(f), fn, scope); Object.assign(outer, made); for (const k in made) cache[k] = made[k];
    return self;
}
