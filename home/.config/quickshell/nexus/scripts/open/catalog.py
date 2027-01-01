#!/usr/bin/python3
"""The list of programs for the window "Install apps" (modules/ii/apps): names, pictures and descriptions from the AppStream
catalogue of the system, read by its own library. Runs for one answer and ends, so the list never stays in memory.

  catalog.py list GROUP [LANG]   the programs of one group ("start": some to begin with)
  catalog.py find WORDS [LANG]   the programs that fit, best first
  catalog.py packages WORDS      other packages of the system with such a name
  catalog.py show ID [LANG]      everything about one (the id of a program, or the name of a package)
  catalog.py cost PACKAGE        what it takes: a sentence for the window"""
import json, os, re, subprocess, sys, unicodedata

sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
import main, table

GROUPS = {"web": {"Network"}, "office": {"Office"}, "pictures": {"Graphics"}, "media": {"AudioVideo", "Audio", "Video"}, "games": {"Game"},
          "learn": {"Education", "Science"}, "code": {"Development"}, "tools": {"Utility", "System", "Settings"}}


def programs(lang):
    """[component] of the catalogue, or None when there is none on this computer."""
    try:
        import gi
        gi.require_version("AppStream", "1.0")
        global S
        from gi.repository import AppStream as S
    except (ImportError, ValueError):
        return None
    pool = S.Pool()
    pool.set_flags(S.PoolFlags.LOAD_OS_CATALOG)
    if lang:
        pool.set_locale(lang)
    try:
        pool.load(None)
    except Exception:  # GLib.Error: one damaged file; the others are there
        pass
    c = pool.get_components_by_kind(S.ComponentKind.DESKTOP_APP)
    return [x for x in (c.as_array() if hasattr(c, "as_array") else c) if x.get_pkgname() and x.get_name()] or None


def desktop(c):
    l = c.get_launchable(S.LaunchableKind.DESKTOP_ID)
    return next(iter(l.get_entries() if l else []), "") or c.get_id()


def picture(c, size):
    best = ""
    for i in sorted((i for i in c.get_icons() if i.get_filename()), key=lambda i: i.get_width()):
        if os.path.exists(i.get_filename()):
            best = i.get_filename()
            if i.get_width() >= size:
                break
    return best


def row(c):
    return {"id": c.get_id(), "package": c.get_pkgname(), "name": c.get_name(), "text": c.get_summary() or "", "icon": picture(c, 64), "installed": bool(main.app(desktop(c)))}


def bare(name):
    return {"id": name, "package": name, "name": name, "text": "", "icon": "", "installed": False}


def plain(s):  # "Écran" is found with "ecran"
    return "".join(ch for ch in unicodedata.normalize("NFKD", s or "") if not unicodedata.combining(ch)).casefold()


def start(all_):
    """What nexus-open itself recommends, in its order."""
    be, by = main.backend(), {}
    for c in all_:
        by.setdefault(c.get_pkgname(), []).append(c)
    out = []
    for key, _, what in table.CATALOGUE:
        o = table.OFFERS[key]
        c = next((c for p in o.get(be, []) for c in by.get(p, []) if desktop(c) in o["ids"]), None)
        if c or len(o.get(be, [])) == 1 and o["ids"]:  # one that the catalogue does not know (on Ubuntu: what comes as a snap)
            out.append(row(c) if c else {**bare(o[be][0]), "name": o["name"], "text": what, "installed": main.installed(o)})
    return out


def find(all_, text):
    want = plain(text).split()
    if not want:
        return []
    hit = []
    for c in all_:
        name, pkg, words, line = plain(c.get_name()), plain(c.get_pkgname()), [plain(k) for k in c.get_keywords()], plain(c.get_summary())
        score = 0
        for w in want:
            s = 0 if name == w else 1 if name.startswith(w) else 2 if pkg == w or re.search(rf"\b{re.escape(w)}", name) else 3 if w in name or w in pkg else 4 if any(k.startswith(w) for k in words) else 5 if re.search(rf"\b{re.escape(w)}", line) else None
            if s is None:
                break
            score += s
        else:
            hit.append((score, name, c))
    return [c for _, _, c in sorted(hit, key=lambda h: h[:2])]


def packages(text):
    w = re.sub(r"[^a-z0-9@_+.-]+", ".", text.strip().lower()).strip(".")
    if len(w) < 2:
        return []
    r = subprocess.run([main.PKG, "search", re.sub(r"([.+])", lambda m: "." if m[1] == "." else "[+]", w)], capture_output=True, text=True, timeout=20)
    names = {n for n in r.stdout.split() if not n.startswith("lib32-")}
    return sorted(names, key=lambda n: (n != w, not n.startswith(w), w not in n, n))[:60]


def show(all_, i):
    c = next((c for c in all_ or [] if c.get_id() == i), None)
    if c:
        dev, text = c.get_developer(), c.get_description() or ""
        return {**row(c), "icon": picture(c, 128), "desktop": desktop(c), "by": (dev.get_name() if dev else "") or "", "licence": c.get_project_license() or "", "web": c.get_url(S.UrlKind.HOMEPAGE) or "", "long": S.markup_convert(text, S.MarkupKind.TEXT).strip() if text else ""}
    if not re.fullmatch(main.PACKAGE, i):
        return None
    r = subprocess.run([main.PKG, "info", i], capture_output=True, text=True, env={**os.environ, "LC_ALL": "C.UTF-8", "LANGUAGE": "C"})
    f = {}
    for l in r.stdout.splitlines():
        if m := re.match(r"(Description(?:-en)?|URL|Homepage|Licenses)\s*: (.*)", l):
            f.setdefault(m[1].removesuffix("-en"), m[2])
    return {**bare(i), "text": f.get("Description", ""), "installed": main.installed({"package": True, "arch": [i]}), "desktop": "", "by": "", "licence": f.get("Licenses", ""), "web": f.get("URL") or f.get("Homepage") or "", "long": ""}


def answer(a):
    what, arg, lang = a[0], a[1], a[2] if len(a) > 2 else ""
    if what == "packages":
        return [bare(n) for n in packages(arg)]
    if what == "cost":
        return main.cost({"arch": [arg], "ubuntu": [arg], "memory": 0})
    all_ = programs(lang)
    if what == "show":
        return show(all_, arg)
    if all_ is None:
        return {"missing": True, "rows": []}
    got = find(all_, arg)[:120] if what == "find" else [] if arg == "start" else sorted((c for c in all_ if GROUPS[arg] & set(c.get_categories())), key=lambda c: plain(c.get_name()))
    return {"rows": start(all_) if what == "list" and arg == "start" else [row(c) for c in got]}


if __name__ == "__main__":
    if len(sys.argv) < 3 or sys.argv[1] not in ("list", "find", "packages", "show", "cost") or sys.argv[1] == "list" and sys.argv[2] not in ("start", *GROUPS):
        sys.exit(__doc__)
    print(json.dumps(answer(sys.argv[1:]), ensure_ascii=False))
