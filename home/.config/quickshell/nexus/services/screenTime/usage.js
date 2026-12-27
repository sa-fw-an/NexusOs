.pragma library
// The arithmetic of screen time, without side effects: services/ScreenTime.qml keeps the clock and the files.
// Splitting at the hour borders after iNiR services/ScreenTime.qml, the periods and the fair comparison ("by this time")
// after impasto scripts/screentime.py (both GPL-3.0).
//
// A day is { apps: { id: { hour: seconds } }, told: [id] }, by the local calendar. `told`: apps whose limit was reported.
// Days are named "2026-01-31", so they sort as text.

function two(n) { return String(n).padStart(2, "0"); }
function key(date) { return `${String(date.getFullYear()).padStart(4, "0")}-${two(date.getMonth() + 1)}-${two(date.getDate())}`; }
// noon: where the clocks change at midnight, a day can begin at 01:00
function dateOf(day) { const p = day.split("-").map(Number); return new Date(p[0], p[1] - 1, p[2], 12); }
function shift(day, by) { const d = dateOf(day); d.setDate(d.getDate() + by); return key(d); }
function isDay(text) { return /^\d{4}-\d\d-\d\d$/.test(text) && key(dateOf(text)) === text; }
function weekOf(day, weekStart) { // the seven days around `day`; weekStart 0 = Sunday
    const first = shift(day, -((dateOf(day).getDay() - weekStart + 7) % 7));
    return [0, 1, 2, 3, 4, 5, 6].map(i => shift(first, i));
}

// [{ day, hour, seconds }] for `seconds` that began at `start` (epoch ms). It walks from quarter to quarter and asks for the hour each
// time, because the clocks do not change on the full hour everywhere (Chatham: at a quarter to three).
function split(start, seconds) {
    const out = [], end = start + Math.max(0, seconds) * 1000;
    if (!isFinite(start) || !isFinite(end)) return out;
    for (let at = start; at < end;) {
        const d = new Date(at);
        const next = Math.min(end, at + 900000 - (d.getMinutes() % 15 * 60 + d.getSeconds()) * 1000 - d.getMilliseconds());
        const day = key(d), hour = d.getHours(), last = out[out.length - 1];
        if (last && last.day === day && last.hour === hour) last.seconds += (next - at) / 1000;
        else out.push({ day: day, hour: hour, seconds: (next - at) / 1000 });
        at = next;
    }
    return out;
}

// How much of the time between two looks at the clocks was use. `steady` stands still while the computer sleeps and does not
// care about somebody setting the time, so a gap in the time of day never counts. More than the longest wait between two looks
// means that the shell itself stood still.
function used(steady, longest) { return isFinite(steady) ? Math.max(0, Math.min(steady, longest)) : 0; }

function has(object, name) { return Object.prototype.hasOwnProperty.call(object, name); }
function empty() { return { apps: {}, told: [] }; }
function known(id) { return typeof id === "string" && id !== "" && id.length <= 200 && id !== "__proto__"; }

function add(day, app, hour, seconds) {
    if (!known(app) || !(seconds > 0)) return;
    if (!has(day.apps, app)) day.apps[app] = {};
    day.apps[app][hour] = (day.apps[app][hour] ?? 0) + seconds;
}

function text(day) {
    const apps = {};
    for (const id of Object.keys(day.apps)) {
        const hours = {};
        for (const h of Object.keys(day.apps[id])) { const s = Math.round(day.apps[id][h]); if (s > 0) hours[h] = s; }
        if (Object.keys(hours).length > 0) apps[id] = hours;
    }
    return JSON.stringify(day.told.length > 0 ? { apps: apps, told: day.told } : { apps: apps }) + "\n";
}

function parse(text) { // whatever the file holds, a day comes back
    const day = empty();
    let raw = null;
    try { raw = JSON.parse(text); } catch (e) {}
    if (!raw || typeof raw !== "object" || !raw.apps || typeof raw.apps !== "object") return day;
    for (const id of Object.keys(raw.apps))
        for (const h of Object.keys(raw.apps[id] ?? {}))
            if (/^(1?\d|2[0-3])$/.test(h) && isFinite(raw.apps[id][h])) add(day, id, Number(h), Math.min(Number(raw.apps[id][h]), 7200));
    if (Array.isArray(raw.told)) day.told = raw.told.filter(known);
    return day;
}

function sum(hours) { let s = 0; for (const h of Object.keys(hours ?? {})) s += hours[h]; return s; }
function appSeconds(day, app) { return has(day.apps, app) ? sum(day.apps[app]) : 0; }
function hoursOf(day, skip) {
    const out = new Array(24).fill(0);
    for (const id of Object.keys(day.apps)) if (!skip.includes(id)) for (const h of Object.keys(day.apps[id])) out[h] += day.apps[id][h];
    return out;
}
function total(list) { return list.reduce((a, b) => a + b, 0); }
function upTo(hours, date) { // the part of a day before this time of day
    const h = date.getHours(), part = (date.getMinutes() * 60 + date.getSeconds()) / 3600;
    return total(hours.slice(0, h)) + hours[h] * part;
}

// Everything a view shows. get: day name => day; first: the oldest day there is ("" = none); hour: only the apps of that hour (-1 = all)
function report(get, mode, day, now, weekStart, first, skip, hour) {
    const today = key(now), week = mode === "week";
    const days = week ? weekOf(day, weekStart) : [day];
    const bars = week ? days.map(d => d > today ? 0 : total(hoursOf(get(d), skip))) : hoursOf(get(day), skip);
    const apps = {};
    for (const d of days) {
        if (d > today) continue;
        const of = get(d).apps;
        for (const id of Object.keys(of)) {
            if (skip.includes(id)) continue;
            const s = hour >= 0 ? of[id][hour] ?? 0 : sum(of[id]);
            if (s > 0) apps[id] = (has(apps, id) ? apps[id] : 0) + s;
        }
    }
    const from = days[0], to = days[days.length - 1], current = from <= today && today <= to;
    // The day of the first start is only part of a day, so nothing is compared with it.
    const step = week ? 7 : 1, before = days.map(d => shift(d, -step));
    let previous = -1;
    if (first !== "" && (week ? first <= before[0] : first < before[0])) {
        previous = 0;
        for (let i = 0; i < days.length; i++) {
            if (days[i] > today) continue;
            const hours = hoursOf(get(before[i]), skip);
            previous += days[i] === today ? upTo(hours, now) : total(hours);
        }
    }
    return {
        mode: week ? "week" : "day", from: from, to: to, days: days, bars: bars, total: total(bars), previous: previous, current: current,
        apps: Object.keys(apps).map(id => ({ app: id, seconds: apps[id] })).sort((a, b) => b.seconds - a.seconds || (a.app < b.app ? -1 : 1)),
        back: first !== "" && first < from, forward: to < today
    };
}

// "less" | "same" | "more", or "" without anything to compare with
function compare(total, previous, slack) { return previous < 0 ? "" : Math.abs(total - previous) < slack ? "same" : total > previous ? "more" : "less"; }

// the top line of a chart, in seconds: a round number not far above the tallest bar
function ceiling(most, week) {
    const steps = week ? [1800, 3600, 7200, 14400, 21600, 28800, 43200, 57600, 86400] : [1200, 3600];
    return steps.find(s => s >= most) ?? most;
}
