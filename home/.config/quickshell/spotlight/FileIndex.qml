pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// The index of files: built at idle priority at most every 10 min (started on open), kept in memory and filtered
// per keystroke; no process per keystroke (DMS DSearchService / plocate idea: search a warm index). The list from
// before is used until the new one is complete, and stays when making it fails.
Scope {
    id: index
    required property var spot
    readonly property var preferredDirs: ["Documents", "Downloads", "Desktop", "Pictures", "Videos", "Music", ".config/nexusos"].map(d => index.spot.home + "/" + d)
    readonly property string path: index.spot.home + "/.cache/nexus/spotlight-files.tsv"
    property string source: ""         // set on the first open (nothing is read before Spotlight is used)
    // the list as it is in the file, one line per entry: "d<tab>depth<tab>path". One piece of text and not an object per
    // entry: 50 000 entries (the limit below) took 46 to 82 MB more as objects
    property string lines: ""
    readonly property int most: 50000   // entries kept; files/filelist.py decides which when there are more
    property string note: ""           // set when the list is not complete
    property bool loaded: false
    property real startedAt: 0
    property real every: 600000
    property bool failed: false
    property string builtFor: ""
    property var proc: null
    FileView {
        path: index.source
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            index.lines = text()
            const more = /^# (\d+)(\+?)\n/.exec(index.lines.slice(0, 40))
            const n = v => Number(v).toLocaleString(Qt.locale(), "f", 0)
            index.note = more ? (more[2] ? "More than " : "") + n(more[1]) + " files, " + n(index.most) + " are listed" : ""
            index.loaded = true
            if (index.spot.open && index.spot.query && (index.spot.mode === "files" || index.spot.mode === "")) { index.spot.searchFiles(); index.spot.rebuild() }
        }
    }
    function folders() {
        const dirs = [].concat(index.spot.prefs.folders ?? ["~"]).filter(f => typeof f === "string" && f).map(f => f.replace(/^~/, index.spot.home))
        return dirs.concat(dirs.includes(index.spot.home) ? [index.spot.home + "/.config/nexusos"] : [])
    }
    function refresh(force) {
        if (index.spot.prefs.files === false && !force) return
        if (!source) source = path
        const dirs = folders()
        const key = dirs.join("|")
        if (proc || (Math.abs(Date.now() - startedAt) < every && key === builtFor)) return
        startedAt = Date.now(); builtFor = key
        // not runP: closing Spotlight must not kill the build
        proc = index.spot.run(["nice", "-n", "19", "ionice", "-c3", "timeout", "90", "python3", "-I", Quickshell.shellPath("files/filelist.py"), path,
            String(most), "60"].concat(dirs), (out, code) => {
            index.proc = null
            // at most 1 % of the time, also for a very big home folder or a slow disk
            index.every = Math.max(600000, 100 * Math.min(90000, Date.now() - index.startedAt))    // it is stopped after 90 s; a longer time was sleep
            index.failed = code !== 0      // the list from before stays
            if (code !== 0) console.warn("spotlight: the list of files was not renewed, files/filelist.py ended with code " + code)
        })
    }
    // ranks index entries whose name contains the query. "ü" is one letter or, in names from a Mac, a u and its dots
    function matches(path, base, ql) {
        ql = ql.normalize("NFC"); base = base.normalize("NFC")
        if (!ql.includes("/")) return base.includes(ql)
        const p = index.spot.lower(path.normalize("NFC")), t = index.spot.lower(path.replace(index.spot.home, "~").normalize("NFC"))
        return /^[~/]/.test(ql) ? t.startsWith(ql) || p.startsWith(ql) : t.includes(ql)
    }
    // the best 40 for a search that mixes everything (deep: 60, for the page with files)
    function search(q, deep) {
        const qp = q.toLowerCase().normalize("NFC")
        const pathQ = q.includes("/"), ql = pathQ ? qp.split("/").pop() : qp
        const list = [], all = lines, want = pathQ && qp.startsWith("~") ? index.spot.home + qp.slice(1) : qp
        // the rest of a line from the query on; without a "/" in the query only inside the name (no "/" may follow).
        // İ and ẞ by hand: "ignore case" does not pair them with their small letters
        const hits = new RegExp(want.replace(/[.*+?^${}()|[\]\\]/g, "\\$&").replace(/i\u0307/g, "(?:i\u0307|\u0130)").replace(/ß/g, "[ß\u1e9e]")
                                .replace(/[^\x00-\x7f]/g, c => c.normalize("NFD") === c ? c : "(?:" + c + "|" + c.normalize("NFD") + ")")
                                + (pathQ ? ".*$" : "[^/\\n]*$"), "gim")
        while (hits.test(all)) {
            const end = hits.lastIndex, p = all.slice(all.lastIndexOf("\n", end - 1) + 1, end).split("\t")
            if (p.length < 3) continue
            const f = { path: p[2], base: p[2].slice(p[2].lastIndexOf("/") + 1).toLowerCase().normalize("NFC"), dir: p[0] === "d", depth: parseInt(p[1]) }
            if (pathQ && !matches(f.path, f.base, qp)) continue
            let s = 100 - f.depth * 6
            // prefer the user's own folders; deep source trees rank last
            if (index.preferredDirs.some(p => f.path.startsWith(p + "/"))) s += 80
            if (f.path.startsWith(index.spot.home + "/src/")) s -= 60
            if (/(^|[\/._-])(backup|backups|bak|old|orig|rejected)([\/._\d-]|$)|~$/i.test(f.path.slice(index.spot.home.length))) s -= 90
            if (f.base === ql) s += 200
            else if (f.base.startsWith(ql)) s += 120
            else if (f.base.split(/[\s\-_.]+/).some(w => w.startsWith(ql))) s += 60
            list.push({ path: f.path, dir: f.dir, depth: f.depth, s: s, i: list.length })
        }
        list.sort((a, b) => b.s - a.s || a.i - b.i) // sort() here mixes what is equal
        return list.slice(0, deep ? 60 : 40)
    }
}
