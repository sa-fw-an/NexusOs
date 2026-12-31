.pragma library
// When a break is due, and when one has been taken. After GNOME Shell's js/misc/breakManager.js (GPL-2.0-or-later, Copyright 2024
// GNOME Foundation, Inc.). Times are seconds since 1970. `kinds` is [{ name, every, length, delay }], `last` the end of the last break by name.

const SHORTEST = 10; // seconds without a key or a move that count as a break

function start() { return { state: "active", kind: "", last: {}, awaySince: 0, told: "" }; } // told: the kind whose message is there

// kinds that were just turned on begin now, the others keep their time
function choose(s, kinds, now) {
    const last = {};
    for (const k of kinds) last[k.name] = Math.min(s.last[k.name] ?? now, now); // a clock that was set back does not put breaks off
    return Object.assign({}, s, { last });
}

// the clock was set back: everything moves with it
function shift(s, by) {
    const last = {};
    for (const k in s.last) last[k] = s.last[k] + by;
    return Object.assign({}, s, { last, awaySince: s.awaySince > 0 ? s.awaySince + by : 0 });
}

// the break that is due (of several the longest), or else the one that comes next
function next(s, kinds, now) {
    const all = kinds.map(k => ({ kind: k, at: s.last[k.name] + k.every }));
    const due = all.filter(b => b.at <= now).sort((a, b) => b.kind.length - a.kind.length);
    return due[0] ?? all.sort((a, b) => a.at - b.at)[0];
}

// { s, wait, say }: the new state, the seconds until it has to be looked at again (0 = no need), and "due", "done" or ""
function step(old, kinds, now, away) {
    const s = choose(old, kinds, now);
    if (kinds.length === 0) return { s: start(), wait: 0, say: "" };
    if (away) {
        if (s.awaySince === 0) s.awaySince = now - SHORTEST;
        const b = next(s, kinds, now);
        // a break that began while the user was away already counts from its time, one that was due before from the moment they left
        const end = Math.max(b.at, s.awaySince) + b.kind.length;
        if (b.at > now) return { s: Object.assign(s, { state: "away", kind: "" }), wait: b.at - now, say: "" };
        if (end > now) return { s: Object.assign(s, { state: "break", kind: b.kind.name }), wait: end - now, say: "" };
        const said = s.told && s.state === "break" && now - end < 60 ? "done" : ""; // nobody waits for the end of a break they do not know of, nor hours later
        return { s: Object.assign(s, { state: "away", kind: "", told: "" }), wait: 0, say: said };
    }
    if (s.awaySince > 0) {
        for (const k of kinds) if (now - s.awaySince >= k.length) s.last[k.name] = now;
        s.awaySince = 0;
    }
    const b = next(s, kinds, now);
    if (b.at > now) return { s: Object.assign(s, { state: "active", kind: "", told: "" }), wait: b.at - now, say: "" };
    const longer = kinds.filter(k => k.length > b.kind.length).map(k => s.last[k.name] + k.every - now).filter(t => t > 0); // takes over when its time comes
    const say = s.told === b.kind.name ? "" : "due"; // back too early: the message is still there
    return { s: Object.assign(s, { state: "due", kind: b.kind.name, told: b.kind.name }), wait: longer.length > 0 ? Math.min(...longer) : 0, say };
}

// all that are due: with one of them put off, the next would come at once
function later(s, kinds, now) {
    const last = Object.assign({}, s.last);
    for (const k of kinds) if (last[k.name] + k.every <= now) last[k.name] = now - k.every + k.delay;
    return Object.assign({}, s, { state: "active", kind: "", told: "", last });
}
function skip(s, kinds, now) {
    const last = Object.assign({}, s.last);
    for (const k of kinds) if (last[k.name] + k.every <= now) last[k.name] = now;
    return Object.assign({}, s, { state: "active", kind: "", told: "", last });
}

// seconds from `now` (a Date) until the next "HH:mm"; a new Date each time, so that a day of 23 or 25 hours is right
function until(now, time) {
    const m = /^(\d{1,2}):(\d{2})$/.exec(time ?? "");
    if (!m) return 0;
    const at = day => new Date(now.getFullYear(), now.getMonth(), now.getDate() + day, Number(m[1]), Number(m[2]));
    const today = at(0);
    return Math.ceil(((today > now ? today : at(1)) - now) / 1000);
}
