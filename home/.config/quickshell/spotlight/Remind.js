.pragma library
// "remind 20 check the oven", "remind me in 1h 30m to call", "remind me to call on friday at 15:30", "remind 5 jan 9am bins"
// -> { at: ms, text } ; null = not about reminders ; { at: 0 } = no time given yet, or one that is not understood

const UNIT = { s: 1e3, m: 6e4, h: 36e5, d: 864e5 }
const WORDS = ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"]
const DAYS = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"], MONTHS = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
const END = "(?![\\w:.]|-\\d)", SEP = "[\\s,]+"
const NUM = "\\d+(?:\\.\\d+)?", WORD = "(?:an?|" + WORDS.slice(1).join("|") + ")"
const LONG = "(?:seconds?|minutes?|hours?|days?|weeks?|fortnights?|months?|years?)"
const U = "(?:" + LONG + "|s|secs?|m|mins?|h|hrs?|d|w|wks?|mos?|yrs?)"
const NOW = "\\s+from\\s+(?:now|today)"
const SPAN = "(?:" + NUM + "\\s*" + U + "(?:\\s*(?:and\\s+)?" + NUM + "\\s*" + U + "|\\d{1,2})?)" + END
const SAID = "(?:half an hour|" + WORD + "\\s+" + LONG + "(?:\\s+and\\s+a\\s+half)?)" + END
const DUR = "(?:in\\s+(?:" + SPAN + "|" + SAID + ")|(?:" + SPAN + "|" + SAID + ")" + NOW + ")"
const CLK = "(?:\\d{1,2}[:.]\\d{2}(?:\\s*[ap]m)?|\\d{1,2}\\s*[ap]m|noon|midnight)(?![\\w:])", HOUR = "\\d{1,2}" + END
const FULL = "(?:sun|mon|tues|wednes|thurs|fri|satur)day", SHORT = "(?:sun|mon|tues?|wed|thu(?:rs?)?|fri|sat)"
const MON = "(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)"
const NTH = "\\d{1,2}(?:st|nd|rd|th)", YEAR = "(?:,?\\s+\\d{4}(?![\\d:]))?"
const DATE = "(?:(?:the\\s+)?(?:" + NTH + "|\\d{1,2})\\s+(?:of\\s+)?" + MON + "\\b" + YEAR + "|" + MON + "\\s+(?:" + NTH + "|\\d{1,2})" + END + YEAR + "|the\\s+" + NTH + "|\\d{4}-\\d{2}-\\d{2})"
const PART = "(?:morning|afternoon|evening|night)"
const FAR = "(?:in\\s+(?:\\d+|" + WORD + ")\\s*(?:days?|weeks?|fortnights?|months?|years?)|(?:\\d+|" + WORD + ")\\s*(?:days?|weeks?|fortnights?|months?|years?)" + NOW + ")"
// a day that is one in any place, and the short names, which are days only next to a time ("sun cream")
const DAY = "(?:(?:the\\s+)?day after tomorrow|today|tomorrow|tonight|this\\s+" + PART + "|next\\s+(?:week|month)|" + FAR
    + "|(?:on\\s+)?(?:" + DATE + "|(?:(?:this|next)\\s+)?" + FULL + ")|(?:on|this|next|on\\s+next)\\s+" + SHORT + ")\\b(?:\\s+" + PART + "\\b)?"
const NEAR = "(?:" + DAY + "|" + SHORT + "\\b(?:\\s+" + PART + "\\b)?)", IN = "(?:in the (?:morning|afternoon|evening)|at night)\\b"
const TIME = "(?:(?:at\\s+)?" + CLK + "|at\\s+" + HOUR + ")"
const CLOCK = "(?:(?:" + NEAR + "|" + IN + ")" + SEP + ")*" + TIME + "(?:" + SEP + "(?:" + DAY + "|" + IN + "|" + SHORT + "(?=\\s*$)))*"
const START = "(?:" + CLOCK + "|" + DUR + "|" + SPAN + "|(?:half an hour|an? (?:minute|hour|day))" + END + "|(?:in\\s+)?" + HOUR + ")"
// at the end of the text only with its keyword, so "remind buy 20 eggs" stays text
const TAIL = "(?:(?=at\\s|.*" + SEP + "at\\s|" + NEAR + ")" + CLOCK + "|" + TIME + "(?:" + SEP + "(?:" + DAY + "|" + IN + "|" + SHORT + "))+|" + DUR + "|in\\s+\\d+)"
const re = (r, f) => new RegExp(r, f ?? "i")
const TEENS = ["thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen"], TENS = ["twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety"]
const BIG = "(?:" + TEENS.join("|") + "|(?:" + TENS.join("|") + ")(?:[\\s-](?:" + WORDS.slice(1, 10).join("|") + "))?)"

function big(w) { // "fifteen", "forty-five"
    const p = w.toLowerCase().split(/[\s-]/)
    return TEENS.includes(p[0]) ? 13 + TEENS.indexOf(p[0]) : 20 + 10 * TENS.indexOf(p[0]) + (p[1] ? WORDS.indexOf(p[1]) : 0)
}
const count = w => /^an?$/.test(w) ? 1 : WORDS.includes(w) ? WORDS.indexOf(w) : Number(w)
const amount = w => re("^" + BIG + "$").test(w) ? big(w) : count(w.toLowerCase())
// "10 to 5", "quarter past 5", "half past 5pm" -> "4:50", "5:15", "17:30"
function spoken(said, way, hour, ap) {
    const min = /^q/i.test(said) ? 15 : /^h/i.test(said) ? 30 : +said, before = /^to$/i.test(way), pm = ap && /^p/i.test(ap)
    const h = (ap ? +hour % 12 + (pm ? 12 : 0) : +hour) - (before ? 1 : 0)
    return (ap ? (h + 24) % 24 : h || 12) + ":" + String(before ? 60 - min : min).padStart(2, "0")
}
// other ways to write a time -> the ways the patterns above know; the words of the reminder itself stay as they are
function usual(t) {
    return t.replace(re("(^|\\bin\\s+)(\\d+),(\\d{1,2})(?=\\s*" + U + "\\b)", "gi"), "$1$2.$3") // 1,5 h
        .replace(re("(^|\\bin\\s+)(" + NUM + "\\s*" + U + ")[.:;](?=\\s|$)", "gi"), "$1$2") // 2 hrs.
        .replace(re("(^|\\bin\\s+)(" + NUM + "|" + WORD + ")\\s+(" + LONG + ")(?:\\s*,\\s*|\\s+)(?:and\\s+)?(" + BIG + "|\\d+|" + WORD + ")\\s+(" + LONG + ")\\b", "gi"),
            (m, a, n, u, n2, u2) => a + amount(n) + " " + u + " " + amount(n2) + " " + u2) // an hour and twenty minutes
        .replace(/\bat\s+(?:a\s+)?(quarter|half(?=\s+past)|5|10|20|25)\s+(?:minutes\s+)?(to|past)\s+(1[0-2]|[1-9])(?:\s*([ap])\.?m\b\.?)?(?![\w:.]|-\d)/gi, (m, said, way, h, ap) => "at " + spoken(said, way, h, ap))
        .replace(/(^|\s)(0?[1-9]|[12]\d|3[01])\.(0?[1-9]|1[0-2])\.(\d{4})(?![\d.])/g, (m, a, d, mo, y) => a + y + "-" + mo.padStart(2, "0") + "-" + d.padStart(2, "0")) // 31.12.2026
        .replace(/(\d\s*)([ap])\.\s?m\b\.?/gi, "$1$2m").replace(/(\d\s*[ap]m|\d[:.]\d\d)\.$/i, "$1")
        .replace(/\bat\s+(\d{1,2})\s*o['\u2019]?\s?clock\b/gi, "at $1")
        .replace(re("\\bin\\s+(" + BIG + ")(?=\\s+" + LONG + "\\b)", "gi"), (m, w) => "in " + big(w))
        .replace(re("(^|\\bin\\s+)(\\d+|" + WORD + ")\\s+and\\s+a\\s+half\\s+(?=" + LONG + "\\b)", "gi"), (m, a, n) => a + count(n.toLowerCase()) + ".5 ")
}

function later(from, n, unit) { // calendar units keep the time of day; 31 January + 1 month is the last of February
    const d = new Date(from), whole = Number.isInteger(n), u = unit[0]
    if (/^(mo|y)/.test(unit)) {
        if (!whole) return from + n * (u === "y" ? 365 : 30) * UNIT.d
        const day = d.getDate(); d.setDate(1); d.setMonth(d.getMonth() + n * (u === "y" ? 12 : 1))
        d.setDate(Math.min(day, new Date(d.getFullYear(), d.getMonth() + 1, 0).getDate())); return d.getTime()
    }
    const days = u === "w" ? 7 : u === "f" ? 14 : u === "d" ? 1 : 0
    if (!days) return from + n * UNIT[u]
    if (!whole) return from + n * days * UNIT.d
    d.setDate(d.getDate() + n * days); return d.getTime()
}
function span(t, now) {
    if (/half an hour/.test(t)) return now + 30 * UNIT.m
    let at = now, m
    const each = re("(" + NUM + "|\\b" + WORD + "\\b)\\s*([a-z]*)", "g"), half = /and\s+a\s+half/.test(t)
    t = t.replace(re("^in\\s+"), "").replace(re(NOW + "$"), "").replace(/\s+and\s+a\s+half/, "")
    while ((m = each.exec(t)) !== null) at = later(at, count(m[1]) + (half ? 0.5 : 0), m[2] || "m")
    return at
}
// the day in the words of t: { day: midnight, week, month } (it comes again next week, next month) ; null = none ; 0 = one that does not exist, or two different ones
function dayOf(t, now) {
    const mid = new Date(now); mid.setHours(0, 0, 0, 0)
    const plus = n => { const d = new Date(mid); d.setDate(d.getDate() + n); return d.getTime() }
    const real = (y, mo, d) => { const x = new Date(y, mo, d); return x.getMonth() === ((mo % 12) + 12) % 12 && x.getDate() === d ? x.getTime() : NaN }
    const found = []
    let m, date = false, month = false
    const take = r => { m = re(r).exec(t); if (m) t = t.replace(m[0], " "); return m }
    if (take("\\bday after tomorrow")) found.push(plus(2))
    if (take("\\b" + FAR)) { const f = re("(\\d+|" + WORD + ")\\s*(" + LONG + ")").exec(m[0]); found.push(new Date(later(mid.getTime(), count(f[1]), f[2])).getTime()) }
    if (take("\\bnext week\\b")) found.push(plus(7))
    if (take("\\bnext month\\b")) found.push(later(mid.getTime(), 1, "month"))
    if (take("\\btomorrow\\b")) found.push(plus(1))
    if (take("\\b(?:today|tonight|this\\s+" + PART + ")\\b")) found.push(plus(0))
    if (take("(\\d{4})-(\\d{2})-(\\d{2})")) { date = true; found.push(real(+m[1], m[2] - 1, +m[3])) }
    else if (take("\\b(\\d{1,2})(?:st|nd|rd|th)?\\s+(?:of\\s+)?(" + MON + ")\\b(?:,?\\s+(\\d{4}))?") || take("\\b(" + MON + ")\\s+(\\d{1,2})(?:st|nd|rd|th)?(?:,?\\s+(\\d{4}))?")) {
        const first = /^\d/.test(m[1]), d = +(first ? m[1] : m[2]), mo = MONTHS.indexOf((first ? m[2] : m[1]).slice(0, 3))
        let y = m[3] ? +m[3] : mid.getFullYear(), at = real(y, mo, d)
        if (!m[3]) for (let k = 0; k < 8 && !(at >= mid.getTime()); k++) at = real(++y, mo, d) // 29 February: the next leap year
        date = true; found.push(at)
    } else if (take("\\bthe\\s+(\\d{1,2})(?:st|nd|rd|th)")) {
        let at = NaN
        for (let k = 0; k < 3 && !(at >= mid.getTime()); k++) at = real(mid.getFullYear(), mid.getMonth() + k, +m[1])
        date = month = true; found.push(at)
    }
    let week = false
    if (take("\\b(next\\s+)?(" + FULL + "|" + SHORT + ")\\b") && !date) { // the date counts in "friday 8 january"
        const to = DAYS.indexOf(m[2].slice(0, 3)), today = mid.getDay(); week = !m[1]
        found.push(plus(m[1] ? 7 - (today + 6) % 7 + (to + 6) % 7 : (to - today + 7) % 7))
    }
    if (!found.length) return null
    return found.some(d => isNaN(d) || d !== found[0]) ? 0 : { day: found[0], week, month }
}
function when(t, now, h12) {
    t = t.toLowerCase().trim()
    let m = /^(?:in\s+)?(\d+)$/.exec(t)
    if (m) return now + Number(m[1]) * UNIT.m
    if (re("^(?:" + DUR + "|" + SPAN + "|" + SAID + ")$").test(t)) return span(t, now)
    m = re("\\b(?:at\\s+)?(" + CLK + ")").exec(t) ?? re("\\bat\\s+(" + HOUR + ")").exec(t)
    if (!m) return 0
    const rest = t.replace(m[0], " "), word = /noon|midnight/.test(m[1])
    let on = dayOf(rest, now)
    if (on === 0) return 0
    const c = /(\d{1,2})(?:[:.](\d{2}))?\s*([ap]m)?/.exec(m[1]), min = c && c[2] ? Number(c[2]) : 0, ap = c ? c[3] : ""
    let h = m[1] === "noon" ? 12 : m[1] === "midnight" ? 0 : Number(c[1]), next = 0
    if (h > 23 || min > 59 || (ap && (h < 1 || h > 12))) return 0
    if (ap) h = h % 12 + (ap === "pm" ? 12 : 0)
    const part = (/morning|afternoon|evening|night/.exec(rest) ?? [""])[0]
    if (part && !ap && !word) {
        if (part === "night" ? h > 4 && h < 12 : part !== "morning" && h < 12) h += 12
        else if (h === 12 && (part === "night" || part === "morning")) h = 0
        else if (h === 12 && part === "evening") { h = 0; next = 1 } // the midnight that ends it
    }
    const early = on && on.day === new Date(now).setHours(0, 0, 0, 0) && new Date(now).getHours() < 5 // the night that began yesterday
    if (part === "night" && on && h < 5 && !early) next = 1 // "tonight at 1" is after midnight
    const at = (day, hour) => { const d = new Date(on ? on.day : now); d.setDate(d.getDate() + day); d.setHours(hour, min, 0, 0); return d.getTime() }
    if (at(next, h) > now) return at(next, h)
    if (part === "night" && early && h < 5) return at(1, h)
    // "at 3:30" after half past three in the morning: this afternoon, on a 12-hour clock
    if (h12 && !ap && !word && !part && h > 0 && h < 12 && at(0, h + 12) > now) return at(0, h + 12)
    if (on && on.month) { on = dayOf(rest, on.day + 36 * UNIT.h); return on ? at(next, h) : 0 } // "the 5th at 9" on the 5th at noon
    return !on ? at(1, h) : on.week ? at(7 + next, h) : 0
}
const lead = /^\s*remind(?:ers?)?(?:\s+me)?(?=\s|$)/i
function parse(raw, now, h12) {
    if (!lead.test(raw)) return null
    const rest = usual(raw.replace(lead, "").trim())
    let m = re("^(" + START + ")(?:[\\s,]+([\\s\\S]*))?$").exec(rest), t = "", text = rest
    if (m) { t = m[1]; text = m[2] ?? "" }
    else if ((m = re("^([\\s\\S]+?)[\\s,]+(" + TAIL + ")$").exec(rest))) { text = m[1]; t = m[2] }
    // "2 pills in 2 hours": a figure alone in front is a number of things when a time stands at the end
    if (/^\d+$/.test(t) && (m = re("^([\\s\\S]+?)[\\s,]+(" + TAIL + ")$").exec(text)) && when(m[2], now, h12)) { text = t + " " + m[1]; t = m[2] }
    // the day at the other end: "friday call mum at 5pm", "9am bins tomorrow"; not "at 5pm prepare for tomorrow"
    if (re(TIME).test(t) && dayOf(t.toLowerCase().replace(re(TIME), " "), now) === null) {
        if ((m = re("^(" + DAY + ")[\\s,]+([\\s\\S]+)$").exec(text))) { t = m[1] + " " + t; text = m[2] }
        else if ((m = re("^([\\s\\S]*?\\S)[\\s,]+(" + DAY + ")$").exec(text)) && !/\b(?:for|about|by|until|till|before|after|of|from|since|every)$/i.test(m[1])) { t += " " + m[2]; text = m[1] }
    }
    let at = t ? when(t, now, h12) : 0
    // "call mum daily", not "read the daily". No (?<!...): QML's engine cannot read it, and then there are no reminders at all
    const often = /^([\s\S]*)\s(?:daily|weekly|monthly|yearly|hourly|(?:on\s+)?(?:weekdays|weekends))$/i.exec(text)
    // what a one-time reminder cannot say, or a time that is only half understood: ask, never guess
    if (re("^(?:every|each)\\s|^(?:and|or)\\s+(?:\\d|" + TIME + ")|^(?:before|after|until|till)\\s+(?:" + TIME + ")|^(?:daily|weekly|monthly|yearly|hourly|weekdays|weekends)$|\\b(?:every|each)(?:\\s+(?:\\w+\\s+)?(?:" + LONG + "|" + PART + "|weekday|" + FULL + "|" + SHORT + "))?$|\\b" + MON + "$").test(text)
        || (often && !/\b(?:the|a|an|my)$/i.test(often[1]))
        || (!re(TIME).test(t) && /^(?:before|after|until|till)\s/i.test(text)) // "10 minutes before 5pm"; not "at 8pm after dinner"
        || /^(?:on\s+)?\d{1,2}([\/.-])\d{1,2}\1(?:\d{4}|\d{2})(?=\s|$)/i.test(text) // 3/4/2027: which is the month?
        || /(?:^|\s)(?:\d{1,2}[\/.]\d{1,2}(?:[\/.](?:\d{2,4})?)?|on\s+\d{1,2}-\d{1,2}(?:-\d{2,4})?)$/i.test(text)
        || (/^(?:in\s+)?\d+$/i.test(t) && re("^(?:(?:\\w+\\s+)?" + LONG + "|mon|yr|y)\\b").test(text))) at = 0
    return { at: at > now && at < now + 36525 * UNIT.d ? at : 0, text: text.trim().replace(/^(?:to|that|about)\s+/i, "").replace(/^[:,-]\s*/, "") }
}
// "in 20 min", "in 1 h 5 min", "in 2 days"
function left(ms) {
    const min = Math.max(1, Math.round(ms / UNIT.m)), h = Math.floor(min / 60)
    return ms < 6e4 ? "in " + Math.max(1, Math.round(ms / 1000)) + " s" : min < 60 ? "in " + min + " min"
        : h < 48 ? "in " + h + " h" + (min % 60 ? " " + min % 60 + " min" : "") : "in " + Math.round(min / 1440) + " days"
}
