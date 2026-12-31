.pragma library
// The guide book: reads ~/.config/nexusos/GUIDE.md and puts the present keys into it. No screen, no processes.
//
// The file is ordinary Markdown. A `## ` heading is a chapter, a `### ` heading a topic in it. <kbd>Super+H</kbd> is a
// shortcut. Remarks that GitHub does not show tell what a line is about:
//   <!-- icon: home -->          the chapter's sign (Material Symbols)
//   <!-- try: spotlight, apps --> buttons of the topic (names from actions.js, anything else is ignored)
//   <!-- bind: Window: Close -->  the row is about the shortcut with this description; `; ` between several,
//                                 "X #" = X 1 to X 10, "X *" = X left, right, up and down
//   <!-- chord: ALT + F4 -->      a shortcut without a description, by its keys as hyprctl names them
//   <!-- page: Wi-Fi -->          a page of Settings; also tab:, setup:, prefix:, widget:

const MARK = /<!--\s*([a-z]+):\s*(.*?)\s*-->/g

// ---------------------------------------------------------------- text

function marksOf(line) {
    const out = {}
    line.replace(MARK, (all, kind, what) => { out[kind] = (out[kind] ?? []).concat(what.split(kind === "try" ? /,\s*/ : /;\s+/).map(x => x.trim()).filter(x => x)); return "" })
    return out
}
function unmarked(line) { return line.replace(MARK, "").replace(/\s+$/, "") }

// "Press <kbd>Super+H</kbd> **now**" -> [{ t: "text", s }, { t: "key", s: "Super+H" }, { t: "bold", s }]
function inline(s) {
    const out = [], re = /<kbd>(.*?)<\/kbd>|`([^`]+)`|\*\*([^*]+)\*\*|\*([^*\s][^*]*)\*|\[([^\]]+)\]\([^)]*\)/g
    let at = 0, m
    const text = x => { if (x) out.push({ t: "text", s: x }) }
    while ((m = re.exec(s)) !== null) {
        text(s.slice(at, m.index))
        if (m[1] !== undefined) out.push({ t: "key", s: m[1] })
        else if (m[2] !== undefined) out.push({ t: "code", s: m[2] })
        else if (m[3] !== undefined) out.push({ t: "bold", s: m[3] })
        else if (m[4] !== undefined) out.push({ t: "text", s: "“" + m[4] + "”" }) // names of buttons and chapters
        else out.push({ t: "text", s: m[5] })
        at = m.index + m[0].length
    }
    text(s.slice(at))
    return out
}
function plain(segs) { return segs.map(x => x.s).join("") }

function cells(line) { // "\|" is a stroke in the text
    return line.trim().replace(/\\\|/g, "\u0001").replace(/^\|/, "").replace(/\|$/, "").split("|").map(c => c.trim().replace(/\u0001/g, "|"))
}

// -> [{ title, icon, topics: [{ title, tries: [], blocks: [{ kind: "p" | "li" | "step" | "code" | "table", ... }] }] }]
function parse(md) {
    const chapters = []
    let chapter = null, topic = null, para = null, table = null, code = null
    const end = () => { para = null; table = null }
    const open = title => { topic = { title: title, tries: [], blocks: [] }; chapter.topics.push(topic); end() }
    for (const raw of (md ?? "").replace(/\r/g, "").split("\n")) {
        if (code) {
            if (/^\s*```/.test(raw)) code = null
            else code.text += (code.text ? "\n" : "") + raw.replace(new RegExp("^ {0," + code.indent + "}"), "")
            continue
        }
        const marks = marksOf(raw), line = unmarked(raw)
        let m
        if ((m = /^##\s+(.+)$/.exec(line))) { chapter = { title: m[1], icon: marks.icon?.[0] ?? "article", topics: [] }; chapters.push(chapter); topic = null; end(); continue }
        if (!chapter) continue // the title and the words above the first chapter are for GitHub
        if (marks.icon) chapter.icon = marks.icon[0]
        if ((m = /^###\s+(.+)$/.exec(line))) { open(m[1]); if (marks.try) topic.tries = marks.try; continue }
        if (!line.trim()) { end(); if (marks.try) { if (!topic) open(""); topic.tries = topic.tries.concat(marks.try) } continue }
        if (/^---+$/.test(line)) { end(); continue }
        if (!topic) open("")
        if ((m = /^(\s*)```/.exec(line))) { code = { kind: "code", text: "", indent: m[1].length }; topic.blocks.push(code); end(); continue }
        if (/^\s*\|/.test(line)) {
            const c = cells(line)
            if (!table) { table = { kind: "table", head: c.map(inline), rows: [] }; topic.blocks.push(table); para = null; continue }
            if (c.every(x => /^:?-+:?$/.test(x))) continue
            table.rows.push({ cells: c.map(inline), marks: marks })
            continue
        }
        table = null
        if ((m = /^(\s*)(?:-|(\d+)\.)\s+(.*)$/.exec(line))) {
            para = { kind: m[2] ? "step" : "li", depth: m[1].length >= 2 ? 1 : 0, number: m[2] ?? "", src: m[3] }
            topic.blocks.push(para)
        } else if (para) para.src += " " + line.trim()
        else { para = { kind: "p", src: line.trim() }; topic.blocks.push(para) }
    }
    for (const c of chapters) for (const t of c.topics) for (const b of t.blocks) if (b.src !== undefined) { b.segs = inline(b.src); delete b.src }
    return chapters
}

// ---------------------------------------------------------------- keys

const NAMES = {
    slash: "/", return: "Enter", period: ".", comma: ",", minus: "−", equal: "=", semicolon: ";", apostrophe: "'", grave: "`", backslash: "\\",
    bracketleft: "[", bracketright: "]", space: "Space", page_up: "PgUp", page_down: "PgDn", left: "←", right: "→", up: "↑", down: "↓",
    escape: "Esc", delete: "Del", print: "PrtSc", tab: "Tab", backspace: "Backspace", home: "Home", end: "End", insert: "Ins",
    "mouse:272": "Left drag", "mouse:273": "Right drag", "mouse:274": "Middle drag", mouse_up: "Scroll ↑", mouse_down: "Scroll ↓",
    super_l: "", super_r: "", xf86poweroff: "Power button", xf86touchpadtoggle: "Touchpad key"
}
const CODES = { 49: "`", 79: "Num 7", 80: "Num 8", 81: "Num 9", 82: "Num −", 83: "Num 4", 84: "Num 5", 85: "Num 6", 86: "Num +", 87: "Num 1", 88: "Num 2", 89: "Num 3", 90: "Num 0" }
const MODS = [[64, "Super"], [4, "Ctrl"], [8, "Alt"], [1, "Shift"]]
const DIRS = ["left", "right", "up", "down"]

function keyName(b) {
    const k = String(b.key ?? "")
    const code = k === "" ? b.keycode : /^code:\d+$/.test(k) ? Number(k.slice(5)) : 0
    if (code) return code >= 10 && code <= 19 ? String((code - 9) % 10) : CODES[code] ?? "Key " + code
    const name = NAMES[k.toLowerCase()]
    if (name !== undefined) return name
    if (/^XF86/.test(k)) return k.slice(4).replace(/([a-z])([A-Z])/g, "$1 $2")
    return k.length === 1 ? k.toUpperCase() : k
}
function capsOf(b) {
    const caps = MODS.filter(m => b.modmask & m[0]).map(m => m[1]), key = keyName(b)
    return key ? caps.concat([key]) : caps
}
// as written in the guide: "Super+1…0", "Super+arrows", "Super+-" -> caps
function written(s) {
    return s.split(/\+(?=.)/).map(x => x.trim()).map(x => x === "arrows" ? "← ↑ ↓ →" : DIRS.includes(x.toLowerCase()) ? NAMES[x.toLowerCase()] : /^1\s*…\s*0$/.test(x) ? "1 … 0" : x === "-" ? "−" : x)
}
function id(caps) { return caps.slice(0, -1).sort().concat(caps.slice(-1)).join("+").toLowerCase() } // whatever the order of the first keys

// the combinations of one description of the binds that are in force: [["Super", "H"], ...]
function combos(binds, what) {
    const all = binds.filter(b => (b.submap ?? "") === "" && b.description && !b.catch_all)
    const out = [], seen = {}
    const put = caps => { const k = id(caps); if (caps.length && !seen[k]) { seen[k] = true; out.push(caps) } }
    const m = /^(.*) ([#*])$/.exec(what)
    if (!m) { for (const b of all) if (b.description.trim() === what) put(capsOf(b)); return out }
    // one of a family: those on their own key (Super+3 for desktop 3) are shown as one, the others by themselves
    const own = {}, others = []
    for (const b of all) {
        const d = b.description.trim()
        if (!d.startsWith(m[1] + " ")) continue
        const which = d.slice(m[1].length + 1).toLowerCase(), key = keyName(b)
        const isNumber = /^\d+$/.test(which)
        if (m[2] === "#" ? !isNumber : !DIRS.includes(which)) continue
        if (key === (isNumber ? String(Number(which) % 10) : NAMES[which])) (own[b.modmask] = own[b.modmask] ?? []).push(b)
        else others.push(capsOf(b))
    }
    for (const mask in own) {
        const mods = MODS.filter(x => Number(mask) & x[0]).map(x => x[1])
        if (own[mask].length >= (m[2] === "#" ? 10 : 4)) put(mods.concat([m[2] === "#" ? "1 … 0" : "← ↑ ↓ →"]))
        else for (const b of own[mask]) put(capsOf(b))
    }
    others.forEach(put)
    return out
}
// "SUPER + mouse_down" -> is it in force?
function hasChord(binds, chord) {
    const p = chord.split("+").map(x => x.trim()), key = p.pop().toLowerCase()
    const mask = p.reduce((n, x) => n | ({ SUPER: 64, CTRL: 4, ALT: 8, SHIFT: 1 }[x.toUpperCase()] ?? 0), 0)
    return binds.some(b => ((b.submap ?? "") === "" || String(b.submap_universal) === "true") && b.modmask === mask && (String(b.key).toLowerCase() === key || (/^code:/.test(key) && Number(key.slice(5)) === b.keycode)))
}

function keysIn(segs) { return segs.filter(s => s.t === "key").map(s => s.s) }

// What to show for a shortcut that the guide names. `binds` null: they could not be read, so the written keys stay.
//   row(marks, segs)  the combinations of a table row: [caps, ...]; none = no key is set
//   key(s)            one shortcut in a sentence: caps, or null when no key is set
function keyring(chapters, binds) {
    const about = {} // written keys -> description
    for (const c of chapters) for (const t of c.topics) for (const b of t.blocks) if (b.kind === "table")
        for (const r of b.rows) if (r.marks.bind) for (const k of keysIn(r.cells[0])) about[id(written(k))] = r.marks.bind
    const cache = {}
    const live = what => cache[what] ?? (cache[what] = combos(binds, what))
    return {
        row: (marks, segs) => {
            const as = keysIn(segs).map(written)
            if (!binds) return as
            if (marks.bind) return [].concat(...marks.bind.map(live))
            if (marks.chord) return as.filter((x, i) => !marks.chord[i] || hasChord(binds, marks.chord[i]))
            return as
        },
        key: s => {
            const caps = written(s), what = about[id(caps)]
            if (!binds || !what) return caps
            const now = [].concat(...what.map(live))
            return now.some(c => id(c) === id(caps)) ? caps : now[0] ?? null
        }
    }
}

// ---------------------------------------------------------------- search

function fold(s) { return s.toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[‘’]/g, "'") }

// Every way to type a combination, whatever the order of its first keys: "super+3" for "Super 1 … 0", "super+left" for the arrows
function typed(caps) {
    const last = caps[caps.length - 1], front = caps.slice(0, -1)
    const each = last === "1 … 0" ? [last, "1…0"].concat("1234567890".split("")) : last === "← ↑ ↓ →" ? [last, "arrows"].concat(DIRS, DIRS.map(d => NAMES[d]))
        : [last].concat(Object.keys(NAMES).filter(k => NAMES[k] === last), last === "−" ? ["-"] : [])
    return each.map(k => id(front.concat([k])))
}
// every place of the book: { chapter, topic, block, row, icon, title, where, text, keys, hay }
function places(chapters, ring) {
    const out = []
    chapters.forEach((c, ci) => {
        out.push({ chapter: ci, topic: -1, block: -1, row: -1, icon: c.icon, title: c.title, where: "",
            text: c.topics.map(t => t.title).filter(t => t).join(", "), caps: [], typed: [], isKeys: false, name: fold(c.title), hay: fold(c.title) })
        const add = (ti, bi, ri, title, text, caps, more, isKeys) => out.push({ chapter: ci, topic: ti, block: bi, row: ri, icon: c.icon, title: title, where: c.title,
            text: text, caps: caps, typed: [].concat(...caps.map(typed)), isKeys: !!isKeys, name: fold(title), hay: fold([title, text, caps.map(k => k.join(" ") + " " + k.join("+")).join(" "), more, c.title].join(" ")) })
        c.topics.forEach((t, ti) => {
            const words = []
            t.blocks.forEach((b, bi) => {
                if (b.kind === "table") b.rows.forEach((r, ri) => {
                    const caps = r.marks.bind || r.marks.chord ? ring.row(r.marks, r.cells[0]) : []
                    const isKeys = !!(r.marks.bind || r.marks.chord)
                    const rest = r.cells.slice(1).map(plain).join("  ")
                    add(ti, bi, ri, isKeys ? rest : plain(r.cells[0]), isKeys ? "" : rest, caps, t.title, isKeys)
                })
                else words.push(b.kind === "code" ? b.text : b.segs.map(s => { const k = s.t === "key" ? ring.key(s.s) : null; return k ? k.join("+") : s.s }).join(""))
            })
            if (words.length) add(ti, -1, -1, t.title || c.title, words.join(" "), [], "")
        })
    })
    return out
}
function letters(s) { return s.replace(/[\s\-–.,:;+]/g, "") }
// all words must be there; a title that begins with them first, then a title that has them, then the text
function search(list, query) {
    const q = fold(query).replace(/\s+/g, " ").trim(), words = q.split(" ").filter(w => w)
    if (!words.length) return []
    const hits = [], combo = id(q.split(/ ?\+ ?| /).filter(k => k))
    list.forEach((p, i) => {
        const keys = p.typed.includes(combo)
        if (!keys && !words.every(w => p.hay.includes(w))) return
        const starts = w => p.name.startsWith(w) || p.name.includes(" " + w)
        const score = keys || p.name === q ? 0 : p.name.startsWith(q) ? 1 : words.every(starts) ? 2 : p.name.includes(q) ? 3 : words.every(w => p.name.includes(w)) ? 4 : p.hay.includes(q) ? 5 : 6
        hits.push({ score: score, i: i, place: p })
    })
    // "wifi" and "shutdown" are Wi-Fi and shut down in the text
    if (!hits.length && letters(q).length > 2) return list.filter(p => letters(p.name).includes(letters(q))).concat(list.filter(p => !letters(p.name).includes(letters(q)) && letters(p.hay).includes(letters(q))))
    return hits.sort((a, b) => a.score - b.score || a.i - b.i).map(h => h.place)
}
// a piece of the text around the first word that was looked for
function excerpt(text, query, max) {
    if (text.length <= max) return text
    const first = fold(query).trim().split(/\s+/)[0] ?? "", at = Math.max(0, fold(text).indexOf(first))
    let from = Math.max(0, at - Math.floor(max / 3))
    if (from > 0) from = text.indexOf(" ", from) + 1
    const more = from + max < text.length, piece = text.slice(from, from + max)
    return (from > 0 ? "… " : "") + (more ? piece.replace(/\s+\S*$/, "") + " …" : piece)
}

// ---------------------------------------------------------------- for the screen

function has(segs, kinds) { return segs.some(s => kinds.includes(s.t)) }

// words that wrap one by one, a key cap with the full stop behind it as one: [{ parts: [{ t, s, caps }], gap }]
function words(segs, ring) {
    const out = []
    let now = null
    const next = () => { if (now) { now.gap = true; now = null } }
    const put = part => { if (!now) { now = { parts: [], gap: false }; out.push(now) } now.parts.push(part) }
    for (const seg of segs) {
        if (seg.t === "key") { put({ t: "key", s: seg.s, caps: ring.key(seg.s) }); continue }
        if (seg.t === "code") { put({ t: "code", s: seg.s.replace(/ $/, "") }); continue }
        seg.s.split(/(\s+)/).forEach(w => { if (/^\s+$/.test(w)) next(); else if (w) put({ t: seg.t, s: w }) })
    }
    return out
}
// how wide the first column of a table is, in letters
function longest(rows) { return Math.max(0, ...rows.map(r => plain(r.cells[0]).length)) }
// "tiling", "Dock, desktop and widgets", "Snap" -> { chapter, topic } or null
function find(chapters, name) {
    const q = fold(name).trim()
    if (!q) return null
    for (const test of [t => t === q, t => t.startsWith(q), t => t.includes(q)]) {
        for (let c = 0; c < chapters.length; c++) if (test(fold(chapters[c].title))) return { chapter: c, topic: -1 }
        for (let c = 0; c < chapters.length; c++) for (let t = 0; t < chapters[c].topics.length; t++) if (test(fold(chapters[c].topics[t].title))) return { chapter: c, topic: t }
    }
    return null
}
