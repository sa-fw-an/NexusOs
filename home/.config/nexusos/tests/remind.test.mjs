// node remind.test.mjs [quickshell folder] : what Spotlight makes of "remind ..." (spotlight/Remind.js)
import { load, eq, end } from "./lib.mjs"
const R = load("spotlight/Remind.js", "parse, left")

const NOW = new Date(2026, 11, 30, 14, 0, 0).getTime() // Wednesday 30 December 2026, 14:00
const show = ms => { const d = new Date(ms), p = n => String(n).padStart(2, "0"); return `${d.getFullYear()}-${p(d.getMonth() + 1)}-${p(d.getDate())} ${p(d.getHours())}:${p(d.getMinutes())}` }
// [typed after "remind ", time or "" when it has to ask, text]
const CASES = [
    // short times
    ["20 check the oven", "2026-12-30 14:20", "check the oven"], ["in 20 check the oven", "2026-12-30 14:20", "check the oven"],
    ["me in 1h 30m to call", "2026-12-30 15:30", "call"], ["me in 1h30 to call", "2026-12-30 15:30", "call"], ["me to call in 5 min", "2026-12-30 14:05", "call"],
    ["half an hour tea", "2026-12-30 14:30", "tea"], ["in an hour tea", "2026-12-30 15:00", "tea"], ["1 hour and 5 minutes tea", "2026-12-30 15:05", "tea"],
    ["in 1.5 hours tea", "2026-12-30 15:30", "tea"], ["in two hours tea", "2026-12-30 16:00", "tea"], ["tea in ten minutes", "2026-12-30 14:10", "tea"],
    ["me to call at 15:30", "2026-12-30 15:30", "call"], ["at 9 bins", "2026-12-31 09:00", "bins"], ["at 13:00 bins", "2026-12-31 13:00", "bins"],
    ["tomorrow 9am bins", "2026-12-31 09:00", "bins"], ["bins tomorrow at 9", "2026-12-31 09:00", "bins"], ["bins at 9am tomorrow", "2026-12-31 09:00", "bins"],
    ["noon lunch", "2026-12-31 12:00", "lunch"], ["at 5pm today call", "2026-12-30 17:00", "call"], ["today 9am call", "", "call"],
    // written another way
    ["at 5 p.m. call", "2026-12-30 17:00", "call"], ["5 p.m call", "2026-12-30 17:00", "call"], ["call at 5 pm.", "2026-12-30 17:00", "call"], ["call at 9 a.m. tomorrow", "2026-12-31 09:00", "call"], ["at 5 o'clock call", "2026-12-31 05:00", "call"],
    ["in 1 and a half hours tea", "2026-12-30 15:30", "tea"], ["in one and a half hours tea", "2026-12-30 15:30", "tea"], ["tea in 2 and a half hours", "2026-12-30 16:30", "tea"],
    ["in fifteen minutes tea", "2026-12-30 14:15", "tea"], ["tea in forty-five minutes", "2026-12-30 14:45", "tea"], ["in twenty minutes tea", "2026-12-30 14:20", "tea"],
    ["in 99999999999999999999 min tea", "", null], ["in 400 years tea", "", null],
    ["me in an hour and 20 minutes to check", "2026-12-30 15:20", "check"], ["in one hour and fifteen minutes tea", "2026-12-30 15:15", "tea"], ["tea in two hours and 30 minutes", "2026-12-30 16:30", "tea"], ["in 1 hour, 30 minutes tea", "2026-12-30 15:30", "tea"], ["in an hour buy 20 eggs", "2026-12-30 15:00", "buy 20 eggs"],
    ["in 1,5 h tea", "2026-12-30 15:30", "tea"], ["1,5h tea", "2026-12-30 15:30", "tea"], ["in 1,5 hours tea", "2026-12-30 15:30", "tea"], ["in 1,000 minutes tea", "", null], ["at 5pm buy 1,5 l milk", "2026-12-30 17:00", "buy 1,5 l milk"],
    ["in 2 hrs. tea", "2026-12-30 16:00", "tea"], ["in 2 h: tea", "2026-12-30 16:00", "tea"], ["in 5 min. tea", "2026-12-30 14:05", "tea"],
    ["at 10 to 5 leave", "2026-12-31 04:50", "leave"], ["at 10 to 5pm leave", "2026-12-30 16:50", "leave"], ["leave at 20 past 5 pm", "2026-12-30 17:20", "leave"], ["at half past 5pm leave", "2026-12-30 17:30", "leave"], ["at quarter to 12pm leave", "2026-12-31 11:45", "leave"], ["at 10 to 1 leave", "2026-12-31 12:50", "leave"], ["at 10 to 12am leave", "2026-12-30 23:50", "leave"], ["at 9 to 5 job", "2026-12-31 09:00", "5 job"],
    // dates in figures: day.month.year is clear, with a slash it has to ask
    ["at 9:00 15.01.2027 tea", "2027-01-15 09:00", "tea"], ["15.1.2027 at 9:00 tea", "2027-01-15 09:00", "tea"], ["tea on 31.12.2026 at 9", "2026-12-31 09:00", "tea"], ["tea at 9 on 31.12.2026", "2026-12-31 09:00", "tea"], ["at 9:00 31.02.2027 tea", "", null],
    ["at 9:00 03/04/2027 tea", "", null], ["at 9 on 03/04/2027 tea", "", null], ["at 5pm update to 1.5.2", "2026-12-30 17:00", "update to 1.5.2"],
    // days, weeks, months
    ["in 2 days call", "2027-01-01 14:00", "call"], ["me in 2 weeks to call", "2027-01-13 14:00", "call"], ["call in 2 weeks", "2027-01-13 14:00", "call"],
    ["in a week call", "2027-01-06 14:00", "call"], ["in two weeks call", "2027-01-13 14:00", "call"], ["2 weeks call", "2027-01-13 14:00", "call"],
    ["in 2 months call", "2027-02-28 14:00", "call"], ["in a month call", "2027-01-30 14:00", "call"], ["in a year call", "2027-12-30 14:00", "call"], ["in 1 fortnight call", "2027-01-13 14:00", "call"],
    ["in 2 weeks at 5pm call", "2027-01-13 17:00", "call"], ["call in 3 days at 9", "2027-01-02 09:00", "call"], ["call 2 weeks from now", "2027-01-13 14:00", "call"],
    ["call next week at 9am", "2027-01-06 09:00", "call"], ["call the day after tomorrow at 9am", "2027-01-01 09:00", "call"],
    // days of the week
    ["me on friday at 5pm to call", "2027-01-01 17:00", "call"], ["call on friday at 5pm", "2027-01-01 17:00", "call"], ["friday 5pm call", "2027-01-01 17:00", "call"],
    ["call at 5pm on Friday", "2027-01-01 17:00", "call"], ["call fri 17:00", "2027-01-01 17:00", "call"], ["call this friday at 5pm", "2027-01-01 17:00", "call"],
    ["call next friday at 5pm", "2027-01-08 17:00", "call"], ["call next monday at 9am", "2027-01-04 09:00", "call"], ["call on wednesday at 5pm", "2026-12-30 17:00", "call"], ["call on wednesday at 9am", "2027-01-06 09:00", "call"],
    ["friday call mum at 5pm", "2027-01-01 17:00", "call mum"], ["tomorrow call mum at 5pm", "2026-12-31 17:00", "call mum"], ["at 5pm call mum on friday", "2027-01-01 17:00", "call mum"], ["9am bins tomorrow", "2026-12-31 09:00", "bins"],
    // dates
    ["call on 5 january at 9am", "2027-01-05 09:00", "call"], ["call on january 5th at 9am", "2027-01-05 09:00", "call"], ["5 jan 9am call", "2027-01-05 09:00", "call"], ["call on friday 8 jan at 5pm", "2027-01-08 17:00", "call"],
    ["call on the 5th at 9am", "2027-01-05 09:00", "call"], ["call on 31 december at 9am", "2026-12-31 09:00", "call"], ["call on 1 march 2028 at 9am", "2028-03-01 09:00", "call"], ["call on 2027-01-05 at 9am", "2027-01-05 09:00", "call"],
    ["call on 30 february at 9am", "", null], ["call on 1 march 2020 at 9am", "", null],
    ["call on the 30th at 5pm", "2026-12-30 17:00", "call"], ["at 17:00 on the 30th call", "2026-12-30 17:00", "call"], ["call on the 30th at 9am", "2027-01-30 09:00", "call"], ["call on the 31st at 9am", "2026-12-31 09:00", "call"], ["call on the 29th at 9am", "2027-01-29 09:00", "call"],
    // parts of the day
    ["call tonight at 8", "2026-12-30 20:00", "call"], ["call tomorrow evening at 6", "2026-12-31 18:00", "call"], ["call tomorrow at 6 in the evening", "2026-12-31 18:00", "call"], ["call friday morning at 9", "2027-01-01 09:00", "call"], ["call tonight at 1", "2026-12-31 01:00", "call"],
    ["tonight at 12 party", "2026-12-31 00:00", "party"], ["in the evening at 7 gym", "2026-12-30 19:00", "gym"], ["in an hour and a half tea", "2026-12-30 15:30", "tea"], ["on 29 february at 9am leap", "2028-02-29 09:00", "leap"],
    // asks rather than guess
    ["call on friday", "", null], ["tomorrow bins", "", null], ["call on 5/1 at 9am", "", null], ["every day at 9 take a pill", "", null], ["take a pill every day at 9am", "", null], ["in 2 business days call", "", null], ["pizza every friday at 5pm", "", null], ["call 05/01 at 9am", "", null], ["call on 5.1. at 9am", "", null], ["in 2 mon tea", "", null], ["call second week of january at 9am", "", null], ["call on friday tomorrow at 5pm", "", null], ["me", "", ""],
    ["10 minutes before 5pm to go", "", null], ["20 minutes after lunch call", "", null], ["at 5pm until 6pm guard", "", null], ["on monday at 9 am and 5 pm pill", "", null], ["in 5 and 10 min tea", "", null],
    ["weekdays at 9 pill", "", null], ["me weekdays at 9", "", null], ["me to take a pill daily at 9", "", null], ["at 9 take a pill on weekdays", "", null],
    // a number of things in front, the time at the end
    ["2 pills in 2 hours", "2026-12-30 16:00", "2 pills"], ["3 eggs at 5pm", "2026-12-30 17:00", "3 eggs"], ["20 check flight at gate 5", "2026-12-30 14:20", "check flight at gate 5"],
    // stays text
    ["at 8pm after dinner take a pill", "2026-12-30 20:00", "after dinner take a pill"], ["at 5pm before dinner call", "2026-12-30 17:00", "before dinner call"], ["at 9 read the daily", "2026-12-31 09:00", "read the daily"],
    ["at 5pm and then home", "2026-12-30 17:00", "and then home"], ["at 5pm read the daily news", "2026-12-30 17:00", "read the daily news"],
    ["buy 20 eggs", "", "buy 20 eggs"], ["at 5pm prepare for tomorrow", "2026-12-30 17:00", "prepare for tomorrow"], ["at 5pm sun cream", "2026-12-30 17:00", "sun cream"], ["sun cream at 5pm", "2026-12-30 17:00", "sun cream"], ["20 watch the weeks report", "2026-12-30 14:20", "watch the weeks report"], ["buy 2 and a half hours of tape at 5pm", "2026-12-30 17:00", "buy 2 and a half hours of tape"], ["talk about twenty minutes of yoga at 5pm", "2026-12-30 17:00", "talk about twenty minutes of yoga"], ["watch dune 2 at 9pm", "2026-12-30 21:00", "watch dune 2"], ["buy 2 weeks of food at 5pm", "2026-12-30 17:00", "buy 2 weeks of food"], ["at 9pm daily backup", "2026-12-30 21:00", "daily backup"], ["at 5pm buy sunday roast", "2026-12-30 17:00", "buy sunday roast"],
]
for (const [q, at, text] of CASES) {
    const r = R.parse("remind " + q, NOW, false);
    eq(`remind ${q}`, [r?.at ? show(r.at) : "", text === null ? null : r?.text], [at, text]);
}
// a 12-hour clock: the next half past three
for (const [q, at] of [["at 3:30 call", "2026-12-30 15:30"], ["at 1 call", "2026-12-31 01:00"]]) eq(`12-hour clock: ${q}`, show(R.parse("remind " + q, NOW, true).at), at);
eq("what is a reminder at all", ["reminder list of things", "remainder", "calendar"].map(q => R.parse(q, NOW, false) !== null), [true, false, false]);
eq("time left", [500, 59000, 6e4, 90 * 6e4, 120 * 6e4, 47 * 36e5, 72 * 36e5].map(R.left), ["in 1 s", "in 59 s", "in 1 min", "in 1 h 30 min", "in 2 h", "in 47 h", "in 3 days"]);
end();
