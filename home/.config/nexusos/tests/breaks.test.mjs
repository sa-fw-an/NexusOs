// node breaks.test.mjs [quickshell folder] : when a break is due and when it was taken (nexus/services/screenTime/breaks.js)
import { load, eq, ok, end } from "./lib.mjs"
const B = load("nexus/services/screenTime/breaks.js", "start, step, later, skip, shift, until")
const EYES = { name: "eyes", every: 1200, length: 20, delay: 180 }, MOVE = { name: "move", every: 1800, length: 300, delay: 180 }

// a day in seconds: `away` are the times [from, to] without a key; the shell looks when the user goes or comes and when `wait` is over
function day(kinds, away, until, act = {}) {
    let s = B.start(), out = [], due = Infinity, was = false, looks = 0
    const T = 1e6
    for (let t = 0; t <= until; t++) {
        const gone = away.some(([a, b]) => t >= a + 10 && t < b)
        if (act[t]) { s = B[act[t]](s, kinds, T + t); due = t }
        if (t > 0 && gone === was && t < due) continue
        was = gone; looks++
        const r = B.step(s, kinds, T + t, gone)
        s = r.s; due = r.wait > 0 ? t + Math.ceil(r.wait) : Infinity
        if (r.say) out.push(`${t} ${r.say} ${s.kind}`.trim())
    }
    ok("looks only when something happens", looks < 60)
    return out
}
eq("nothing chosen", day([], [[5, 900]], 9000), [])
eq("eyes, never away: told once", day([EYES], [], 9000), ["1200 due eyes"])
eq("eyes, taken at once", day([EYES], [[1200, 1230]], 2000), ["1200 due eyes", "1220 done"])
eq("the next one counts from the return", day([EYES], [[1200, 1230]], 2430), ["1200 due eyes", "1220 done", "2430 due eyes"])
eq("long overdue: the break counts from the moment they left", day([EYES], [[3000, 3040]], 3100), ["1200 due eyes", "3020 done"])
eq("back too early: not told again", day([EYES], [[1200, 1215], [1300, 1330]], 1400), ["1200 due eyes", "1320 done"])
eq("a pause of their own before it was due", day([EYES], [[1100, 1130]], 2329), [])
eq("too short a pause changes nothing", day([EYES], [[1100, 1115]], 1300), ["1200 due eyes"])
eq("the pause goes over into the break: nobody knows of it, no sound", day([EYES], [[1190, 1300]], 1400), [])
eq("away long before it was due: no sound in an empty room", day([EYES], [[600, 3000]], 4000), [])
eq("eyes ignored, a short pause, then moving is due: told", day([EYES, MOVE], [[1830, 1865]], 3505), ["1200 due eyes", "1800 due move"])
eq("moving falls due during a pause: it takes over", day([EYES, MOVE], [[1790, 1825]], 3505), ["1200 due eyes", "1825 due move"])
eq("left before it was due, back in the middle of it", day([MOVE], [[1700, 1900]], 2000), ["1900 due move"])
eq("both", day([EYES, MOVE], [[1200, 1230], [1800, 2110]], 2200), ["1200 due eyes", "1220 done", "1800 due move", "2100 done"])
eq("both due: the longer one", day([{ ...EYES, every: 1800 }, MOVE], [], 1900), ["1800 due move"])
eq("put off", day([EYES], [], 1500, { 1210: "later" }), ["1200 due eyes", "1390 due eyes"])
eq("skipped", day([EYES], [], 2500, { 1210: "skip" }), ["1200 due eyes", "2410 due eyes"])
eq("both put off together", day([{ ...EYES, every: 1800 }, MOVE], [], 2100, { 1810: "later" }), ["1800 due move", "1990 due move"])
{ // asleep in the middle of a break: no sound hours later
    let s = B.step(B.start(), [EYES], 1000, false).s
    s = B.step(s, [EYES], 2200, false).s; s = B.step(s, [EYES], 2215, true).s
    eq("in the break", s.state, "break")
    const r = B.step(s, [EYES], 40000, true); eq("woke up", r.say, "")
    eq("rested after a night", B.step(r.s, [EYES], 40100, false).wait, 1200)
}
{ // clock set back by a day, a kind turned on later, one turned off while it was due
    const s = B.step(B.start(), [EYES], 200000, false).s
    eq("clock set back", B.step(s, [EYES], 113600, false).wait, 1200)
    eq("a new one starts now", B.step(s, [EYES, MOVE], 201000, false).s.last, { eyes: 200000, move: 201000 })
    eq("all off", B.step(B.step(s, [EYES], 201200, false).s, [], 201201, false), { s: B.start(), wait: 0, say: "" })
}
const at = (h, m, s = 0) => new Date(2026, 11, 31, h, m, s)
{ // the clock goes back an hour while the user is away
    let s = B.step(B.start(), [EYES], 100000, false).s; s = B.step(s, [EYES], 101210, false).s; s = B.step(s, [EYES], 101215, true).s
    s = B.shift(s, -3600)
    eq("clock set back while away: the pause counts", B.step(s, [EYES], 101715 - 3600, false).wait, 1200)
    eq("... and nothing is put off while working", B.step(B.shift(B.step(B.start(), [EYES], 5000, false).s, -3600), [EYES], 5600 - 3600, false).wait, 600)
}
eq("bedtime today", B.until(at(22, 0), "22:30"), 1800)
eq("bedtime this minute is tomorrow's", B.until(at(22, 30), "22:30"), 86400)
eq("after midnight", B.until(at(23, 30), "00:15"), 2700)
eq("no time", [B.until(at(1, 0), ""), B.until(at(1, 0), "late")], [0, 0])
end()
