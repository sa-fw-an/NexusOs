.pragma library
// A desktop put together from several setups. `mix` names the setup each place comes from ({ bar: "fluid", lock: "hud" });
// whole() makes of it what a setup.json holds, so that the rest of the shell sees one setup like any other.

const PLACES = ["bar", "dashboard", "dock", "desktop", "lock", "style"];
const DESKTOP = ["scene", "bars"]; // parts that belong to the wallpaper and its widgets
const KEYS = { bar: /^(bar\.|appearance\.)/, dock: /^dock\./, desktop: /^background\./ }; // of Setups.configKeys

// the bar of some setups is a frame that also draws the Dashboard, the messages, the volume and the music card
function framed(s) { return !!s?.parts?.bar && !!s.parts.osd; }
function at(s, file) { return `../${s.id}/${file}`; }
function norm(path) { // "../hud/../fluid/Frame.qml" is Fluid's
    const out = [];
    for (const p of path.split("/")) if (p === ".." && out.length > 0 && out[out.length - 1] !== "..") out.pop(); else out.push(p);
    return out.join("/");
}

// the setups that have something of their own for a place; the standard desktop always has
function choices(place, list) {
    const path = s => norm(at(s, place === "lock" ? s.lock : s.parts[place]));
    return list.filter(s => {
        if (place === "dashboard" && framed(s)) return false;
        if (place === "desktop") return s.parts?.scene || Object.keys(s.faces ?? {}).length > 0;
        if (place === "style") return s.style !== "nexusos" || Object.keys(s.styleOverrides ?? {}).length > 0;
        if (!(place === "lock" ? s.lock : s.parts?.[place])) return false;
        return path(s).startsWith(`../${s.id}/`); // a borrowed one is offered by the setup it is from
    }).map(s => s.id);
}

// what a setup is made of, as a mix: the start when one place of it is changed
function of(s, list, base) {
    if (s?.mix) return Object.assign({}, s.mix);
    const id = s?.own ? s.base : s?.id, b = list.find(q => q.id === id), out = {};
    for (const p of PLACES) {
        const all = choices(p, list), file = p === "lock" ? b?.lock : b?.parts?.[p];
        if (all.includes(id)) out[p] = id;
        else if (file && !(p === "dashboard" && framed(b))) out[p] = all.find(o => { const q = list.find(x => x.id === o); return norm(at(q, p === "lock" ? q.lock : q.parts[p])) === norm(at(b, file)); }) ?? base;
        else out[p] = base;
    }
    return out;
}

function whole(mix, list) {
    const from = p => list.find(s => s.id === mix?.[p]);
    const bar = from("bar"), dash = framed(bar) ? null : from("dashboard"), dock = from("dock"), desk = from("desktop"), lock = from("lock");
    const parts = {}, faces = {};
    const take = (s, wanted) => { for (const k in s?.parts ?? {}) if (wanted(k)) parts[k] = norm(at(s, s.parts[k])); };
    take(desk, k => DESKTOP.includes(k));
    if (bar?.parts?.bar) take(bar, k => !DESKTOP.includes(k) && k !== "dock" && (k !== "dashboard" || framed(bar)));
    if (!framed(dash)) take(dash, k => k === "dashboard");
    take(dock, k => k === "dock");
    for (const t in desk?.faces ?? {}) faces[t] = Object.assign({}, desk.faces[t], { file: norm(at(desk, desk.faces[t].file)) });
    return { parts: parts, barPlaces: bar?.parts?.bar ? bar.barPlaces : undefined, lock: lock?.lock ? norm(at(lock, lock.lock)) : "",
        faces: faces, widgetTypes: desk?.widgetTypes ?? [], glass: desk?.glass === true };
}

// the parts that go or come when `was` becomes `now`
function changed(was, now) {
    const a = was?.parts ?? {}, b = now?.parts ?? {};
    return Object.keys(Object.assign({}, a, b)).filter(k => k !== "scene" && a[k] !== b[k]);
}
function names(mix, list, base) { // for "Mixed from ..."
    const own = framed(list.find(s => s.id === mix?.bar)); // it brings its Dashboard
    const ids = PLACES.filter(p => !(own && p === "dashboard")).map(p => mix?.[p]).filter((id, i, all) => id && id !== base && all.indexOf(id) === i);
    return ids.map(id => list.find(s => s.id === id)?.name).filter(n => n);
}
