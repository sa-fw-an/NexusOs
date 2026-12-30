.pragma library
// JSON and Lua write a string the same way but for \u0001, which is \u{0001} in Lua
function luaString(s) { return JSON.stringify(s).replace(/\\(?:u([0-9a-f]{4})|.)/gi, (m, code) => code ? `\\u{${code}}` : m); }
// a JavaScript value written as Lua source, for `hyprctl eval` and the generated Hyprland files
function luaValue(v, indent) {
    indent = indent ?? "";
    if (v === null || v === undefined) return "nil";
    if (typeof v === "boolean") return v ? "true" : "false";
    if (typeof v === "number") return Number.isFinite(v) ? (Number.isInteger(v) ? `${v}` : `${Math.round(v * 1000) / 1000}`) : "0";
    if (typeof v === "string") return luaString(v);
    if (Array.isArray(v)) return `{ ${v.map(x => luaValue(x, indent)).join(", ")} }`;
    const inner = indent + "    ";
    const parts = Object.keys(v).map(k => {
        const name = /^[A-Za-z_][A-Za-z0-9_]*$/.test(k) ? k : `[${luaString(k)}]`;
        return `${inner}${name} = ${luaValue(v[k], inner)}`;
    });
    return parts.length ? `{\n${parts.join(",\n")}\n${indent}}` : "{}";
}
