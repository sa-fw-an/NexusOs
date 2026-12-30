.pragma library
// Read/write a dotted path inside Config.options, e.g. get(Config.options, "bar.autoHide.enable")
function get(root, path) {
    let o = root;
    for (const k of path.split(".")) {
        if (o === undefined || o === null) return undefined;
        o = o[k];
    }
    return o;
}
function set(root, path, value) {
    const keys = path.split(".");
    let o = root;
    for (let i = 0; i < keys.length - 1; i++) o = o[keys[i]];
    o[keys[keys.length - 1]] = value;
}

// "/data/me/Music" -> "~/Music"; "/data/me2/Music" and "/mnt/data/me/Music" are other folders
function tilde(path, home) {
    return path === home || path.startsWith(home + "/") ? "~" + path.slice(home.length) : path;
}
