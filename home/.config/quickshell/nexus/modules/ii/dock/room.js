.pragma library
// When the Dock makes room: tests/window-dock.test.mjs.
// The rule: the Dock comes or goes only on an answer of Hyprland that was asked for after the last event. Answers and events
// arrive in any order, so an older one can still show the picture from before; acting on it made the Dock leave, come back and
// leave again. Until the right answer is there, everything stays as it is.
function asks() { return { events: 0, at: -1, busy: false }; }

// an event after which a window can lie elsewhere, or another desktop is shown
const NOISE = ["screencast", "custom", "activelayout", "submap", "bell", "openlayer", "closelayer", "windowtitle", "activewindow", "urgent", "lockgroups", "ignoregrouplock"];
function counts(name, data) {
    if (name === "snapdrag") return String(data).startsWith("end");
    return !NOISE.includes(name.endsWith("v2") ? name.slice(0, -2) : name);
}
function event(a) { a.events++; return start(a); }
// true: send the question now. false: one is on its way
function start(a) { if (a.busy) return false; a.busy = true; a.at = a.events; return true; }
// true: this answer counts. false: something happened since it was asked, ask again
function arrived(a) { a.busy = false; return a.at === a.events; }

// the reply to "[[BATCH]]j/clients;j/monitors" -> { clients, monitors }, null = broken
function parse(text) {
    const p = text.split("\n\n\n");
    if (p.length !== 2) return null;
    try {
        const clients = JSON.parse(p[0]), monitors = JSON.parse(p[1]);
        return Array.isArray(clients) && Array.isArray(monitors) && monitors.length > 0 ? { clients: clients, monitors: monitors } : null;
    } catch (e) { return null; }
}

// the windows to be seen on this screen. held: { address, at, size } of a window that is being carried
function seen(places, name) {
    const m = places?.monitors.find(m => m.name === name);
    if (!m) return [];
    const ws = m.activeWorkspace?.id, sp = m.specialWorkspace?.name ?? "";
    return places.clients.filter(w => w.monitor === m.id && !w.hidden && w.mapped !== false && (w.workspace?.id === ws || (sp.length > 0 && w.workspace?.name === sp)))
        .map(w => w.address === places.held?.address ? { address: w.address, at: places.held.at, size: places.held.size, fullscreen: 0 } : w);
}
// does one of them reach into the box { l, t, r, b }, or fill the screen?
function covered(wins, box) {
    return wins.some(w => (w.fullscreen ?? 0) > 0 || (w.at[0] < box.r && w.at[0] + w.size[0] > box.l && w.at[1] < box.b && w.at[1] + w.size[1] > box.t));
}
