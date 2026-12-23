.pragma library
// "remind 20 check the oven", "remind me in 1h 30m to call", "remind me to call at 15:30", "remind tomorrow 9am bins"
// -> { at: ms, text } ; null = not about reminders ; { at: 0 } = no time given yet

const UNIT = { s: 1e3, m: 6e4, h: 36e5, d: 864e5 }
const NUM = "\\d+(?:\\.\\d+)?"
const U = "(?:s|secs?|seconds?|m|mins?|minutes?|h|hrs?|hours?|d|days?)"
const DUR = "(?:half an hour|an? (?:minute|hour|day)|" + NUM + "\\s*" + U + "(?:\\s*(?:and\\s+)?" + NUM + "\\s*" + U + "|\\d{1,2})?)(?![\\w:.])"
const CLK = "(?:\\d{1,2}[:.]\\d{2}(?:\\s*[ap]m)?|\\d{1,2}\\s*[ap]m|noon|midnight)(?![\\w:])"
const DAY = "(?:today|tomorrow)"
const WHEN = "(?:(?:in\\s+)?" + DUR + "|in\\s+\\d+(?![\\w:.])|(?:" + DAY + "\\s+)?(?:at\\s+)?" + CLK + "(?:\\s+" + DAY + "\\b)?|(?:" + DAY + "\\s+)?at\\s+\\d{1,2}(?![\\w:.])(?:\\s+" + DAY + "\\b)?)"
// at the end of the text only with its keyword, so "remind buy 20 eggs" stays text
const TAIL = "(?:in\\s+" + DUR + "|in\\s+\\d+|(?:" + DAY + "\\s+)?at\\s+(?:" + CLK + "|\\d{1,2})(?:\\s+" + DAY + ")?|" + DAY + "\\s+" + CLK + ")"

function when(t, now, h12) {
    t = t.toLowerCase().trim()
    let m = /^(?:in\s+)?(\d+)$/.exec(t)
    if (m) return now + Number(m[1]) * UNIT.m
    if (new RegExp("^(?:in\\s+)?" + DUR + "$").test(t)) {
        if (/half an hour/.test(t)) return now + 30 * UNIT.m
        m = /\ban? (minute|hour|day)/.exec(t)
        if (m) return now + UNIT[m[1][0]]
        let ms = 0, last = ""
        const re = /(\d+(?:\.\d+)?)\s*([a-z]*)/g
        while ((m = re.exec(t)) !== null) { last = m[2] ? m[2][0] : "m"; ms += Number(m[1]) * UNIT[last] }
        return now + ms
    }
    const tomorrow = /tomorrow/.test(t), today = /today/.test(t)
    m = /(\d{1,2})(?:[:.](\d{2}))?\s*([ap]m)?/.exec(t)
    let h = /noon/.test(t) ? 12 : /midnight/.test(t) ? 0 : m ? Number(m[1]) : NaN
    const min = m && m[2] ? Number(m[2]) : 0, ap = m ? m[3] : "", word = /noon|midnight/.test(t)
    if (isNaN(h) || h > 23 || min > 59 || (ap && (h < 1 || h > 12))) return 0
    if (ap) h = h % 12 + (ap === "pm" ? 12 : 0)
    const at = (day, hour) => { const d = new Date(now); d.setDate(d.getDate() + day); d.setHours(hour, min, 0, 0); return d.getTime() }
    if (tomorrow) return at(1, h)
    if (at(0, h) > now) return at(0, h)
    // "at 3:30" after half past three in the morning: this afternoon, on a 12-hour clock
    if (h12 && !ap && !word && h > 0 && h < 12 && at(0, h + 12) > now) return at(0, h + 12)
    return today ? 0 : at(1, h)
}
const lead = /^\s*remind(?:ers?)?(?:\s+me)?(?=\s|$)/i
function parse(raw, now, h12) {
    if (!lead.test(raw)) return null
    const rest = raw.replace(lead, "").trim()
    let m = new RegExp("^(" + WHEN + "|\\d+(?![\\w:.]))(?:\\s+([\\s\\S]*))?$", "i").exec(rest)
    let t = "", text = rest
    if (m) { t = m[1]; text = m[2] ?? "" }
    else {
        m = new RegExp("^([\\s\\S]+?)\\s+(" + TAIL + ")$", "i").exec(rest)
        if (m) { text = m[1]; t = m[2] }
    }
    const at = t ? when(t, now, h12) : 0
    return { at: at > now ? at : 0, text: text.trim().replace(/^(?:to|that|about)\s+/i, "").replace(/^[:,-]\s*/, "") }
}
// "in 20 min", "in 1 h 5 min", "in 2 days"
function left(ms) {
    const min = Math.max(1, Math.round(ms / UNIT.m)), h = Math.floor(min / 60)
    return ms < 6e4 ? "in " + Math.max(1, Math.round(ms / 1000)) + " s" : min < 60 ? "in " + min + " min"
        : h < 48 ? "in " + h + " h" + (min % 60 ? " " + min % 60 + " min" : "") : "in " + Math.round(min / 1440) + " days"
}
