pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// all emoji with their names (about 1900, from the list of the shell), and the search in them. Read on the first use, dropped on close
Scope {
    id: emoji
    required property var spot
    property var all: []                // { e, n }: the sign, the words of its line
    property string path: ""
    function drop() { all = []; path = "" }

    FileView {
        path: emoji.path
        printErrors: false
        onLoadFailed: if (emoji.path) emoji.failed = true
        onLoaded: {
            emoji.failed = false
            const t = text()
            const i = t.lastIndexOf("\n### DATA ###")
            const arr = []
            for (const line of (i >= 0 ? t.slice(i + 14) : "").split("\n")) {
                const sp = line.indexOf(" ")
                if (sp > 0) arr.push({ e: line.slice(0, sp), n: line.slice(sp + 1).trim() })
            }
            emoji.all = arr
            if (emoji.spot.mode === "emoji") emoji.spot.rebuild()
        }
    }
    function load() {
        if (!path) { failed = false; path = emoji.spot.home + "/.config/hypr/hyprland/scripts/fuzzel-emoji.sh" }
        if (!namesLoaded) {
            namesLoaded = true
            // Unicode names (GNOME Characters / macOS Character Viewer show only the name), once per session.
            // Old Unicode 1.0 names ("heavy black heart", "black sun with rays", "white medium star") are cut back
            // to the list's own CLDR name where they share the last word: ❤️ red heart, ☀️ sun, ⭐ star (as macOS)
            emoji.spot.run(["python3", "-c",
                "import json,sys,re,unicodedata as u\n" +
                "t=open(sys.argv[1],encoding='utf-8').read(); i=t.rfind('\\n### DATA ###'); o={}\n" +
                "for l in (t[i+14:] if i>=0 else '').splitlines():\n" +
                " e=l.split(' ')[0]; c=[x for x in e if x not in '\\ufe0f\\u200d' and not 0x1f3fb<=ord(x)<=0x1f3ff]\n" +
                " if len(c)==1:\n" +
                "  try: n=u.name(c[0]).lower()\n" +
                "  except ValueError: continue\n" +
                "  L=l.split(' ')[1:6]; W=n.split(); old=re.search(r'\\b(black|white|heavy|medium|sign)\\b',n)\n" +
                "  for k,w in enumerate(reversed(W)):\n" +
                "   if w in L and (k==0 or old): n=' '.join(L[:L.index(w)+1]); break\n" +
                "  o[e]=n\n" +
                "print(json.dumps(o))", path], out => { try { emoji.names = JSON.parse(out) } catch (e) { emoji.namesLoaded = false } })
        }
    }
    property var names: ({})
    property bool namesLoaded: false
    property bool failed: false
    // an emoji's name: its Unicode name, else the first words of the list entry before its keywords repeat
    function nameOf(it) {
        let n = names[it.value]
        if (!n) {
            const w = (it.title ?? "").split(" "), out = []
            for (const x of w) { if (out.includes(x) || x.includes(":") || out.length >= 4) break; out.push(x) }
            n = out.join(" ")
        }
        return n ? n.charAt(0).toUpperCase() + n.slice(1) : "Emoji"
    }
    // the everyday answer for a generic word comes first (Unicode names alone rank ♥ "heart suit" over ❤️)
    readonly property var popular: ({ heart: "❤️", love: "❤️", smile: "🙂", happy: "😊", laugh: "😂", lol: "😂", like: "👍", thumbs: "👍",
        ok: "👌", fire: "🔥", star: "⭐", check: "✅", yes: "✅", no: "❌", thanks: "🙏", pray: "🙏", cry: "😢", sad: "😢", party: "🎉",
        eyes: "👀", rocket: "🚀", clap: "👏", wave: "👋", think: "🤔", cool: "😎", wink: "😉", kiss: "😘", angry: "😠", sun: "☀️", moon: "🌙" })
    function search(q) {
        let arr
        if (!q) {
            const rec = (emoji.spot.usage.emoji ?? []).map(e => all.find(x => x.e === e)).filter(x => x)
            arr = rec.concat(all.filter(x => !(emoji.spot.usage.emoji ?? []).includes(x.e)))
        } else {
            const words = q.split(/\s+/).filter(w => w)
            const stem = w => w.replace(/(ing|es|s|e)$/, "")
            const w0 = words[0], s0 = stem(w0)
            const hits = []
            all.forEach((x, i) => {
                const n = emoji.spot.lower(x.n)
                if (!words.every(w => n.includes(w))) return
                const name = emoji.spot.lower(names[x.e] ?? "") || n
                const nw = name.split(/[\s:-]+/), kw = n.split(/\s+/)
                const s = (popular[q] ?? "").replace(/\ufe0f/g, "") === x.e.replace(/\ufe0f/g, "") ? 120
                        : name === q ? 100 : name.startsWith(q) && !name.startsWith(q + " ") ? 90
                        : nw.some(w => w === w0 || (s0.length >= 3 && stem(w) === s0)) ? 70
                        : kw.some(w => w === w0) ? 60
                        : nw.some(w => w.startsWith(w0)) ? 50
                        : kw.some(w => w.startsWith(w0)) ? 30 : 10
                hits.push({ x: x, s: s, len: nw.length, i: i, u: (emoji.spot.usage.emoji ?? []).includes(x.e) ? 1 : 0, cp: x.e.codePointAt(0) })
            })
            // (Unicode names are not CLDR names: ❤️ is "heavy black heart", so name length is only the last tie-break)
            hits.sort((a, b) => (b.s - a.s) || (b.u - a.u) || (a.cp - b.cp) || (a.len - b.len) || (a.i - b.i))
            arr = hits.map(h => h.x)
        }
        return (q ? arr.slice(0, 300) : arr).map(x => emoji.spot.mk({ key: "emoji:" + x.e, section: "", title: x.n, emoji: x.e, kind: "emoji", value: x.e }))
    }
}
