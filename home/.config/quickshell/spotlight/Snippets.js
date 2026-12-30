.pragma library
// Text snippets in one plain file (~/.local/share/nexus/snippets.md), easy to edit by hand:
//   ## name
//   the text, any number of lines
// Lines before the first "## " are notes and are kept. A text line that itself starts with "## " is stored as "\## ".

function parse(raw) {
    const list = [], notes = []
    let cur = null
    for (const line of (raw || "").replace(/\r\n/g, "\n").split("\n")) {
        const m = /^## +(.*\S)\s*$/.exec(line)
        if (m) { cur = { name: m[1], lines: [] }; list.push(cur) }
        else if (cur) cur.lines.push(line.replace(/^\\(\\*## )/, "$1"))
        else notes.push(line)
    }
    return {
        notes: notes.join("\n").replace(/\n+$/, ""),
        list: list.map(s => ({ name: s.name, text: s.lines.join("\n").replace(/\n+$/, "") })).filter(s => s.text.length > 0)
    }
}
function format(data) {
    const body = data.list.map(s => "## " + s.name + "\n" + s.text.replace(/\n+$/, "").replace(/^(\\*## )/gm, "\\$1") + "\n").join("\n")
    return (data.notes ? data.notes + "\n\n" : "") + body
}
function cleanName(s) { return (s || "").replace(/\s+/g, " ").trim().slice(0, 60) }
// adds the snippet, or replaces the one with the same name (upper / lower case ignored); `was` = its old name on a rename
function put(data, name, text, was) {
    const same = (a, b) => (a || "").toLowerCase() === (b || "").toLowerCase()
    const at = data.list.findIndex(s => same(s.name, was || name))
    const list = data.list.filter(s => !same(s.name, name) && !(was && same(s.name, was)))
    list.splice(at < 0 ? list.length : Math.min(at, list.length), 0, { name: name, text: text })
    return { notes: data.notes, list: list }
}
// only the one with this text: a file edited by hand can have a name twice
function remove(data, name, text) {
    const at = data.list.findIndex(s => s.name === name && (text === undefined || s.text === text))
    return { notes: data.notes, list: data.list.filter((s, i) => i !== at) }
}
