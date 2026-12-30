#!/usr/bin/env python3
"""Short fallback themes in place of the long chain. GTK 4 goes through every icon name of a theme once per folder when it
loads it: with Papirus and breeze behind our icons (hundreds of folders) that takes a second, twice in every program. "More" (and
More2, ... one per theme of the old chain) holds only the names our own themes lack, in few folders. Copies, not links: a Flatpak
app sees the icons of the home folder but /usr/share is its own, and an updated pack leaves no broken links. On btrfs they share
the space. The picture stays the same in every program: the themes are asked in the old order, and the folders keep their order
(GTK takes the last of two that fit equally well; Qt goes by the order in the icon cache); only neighbours that differ in nothing but the kind become one."""
import configparser, fcntl, hashlib, os, shutil, struct, subprocess, sys, time
KEYS = ("Size", "Scale", "Type", "MinSize", "MaxSize", "Threshold", "Context")


def read(roots, theme):
    """-> (folder, [(sub, key)], parents) or None; key = what decides which size is taken, and the kind where Qt asks for it"""
    for r in roots:
        d = os.path.join(r, theme)
        if os.path.isfile(os.path.join(d, "index.theme")):
            break
    else:
        return None
    c = configparser.RawConfigParser(strict=False); c.optionxform = str
    c.read(os.path.join(d, "index.theme"), encoding="utf-8")
    g = c["Icon Theme"]; subs = []
    for s in (g.get("Directories", "") + "," + g.get("ScaledDirectories", "")).split(","):
        s = s.strip()
        if s and c.has_section(s) and os.path.isdir(os.path.join(d, s)):
            o = c[s]; size = int(o.get("Size", "0")); typ = o.get("Type", "Threshold")
            subs.append((s, (size, int(o.get("Scale", "1")), typ, int(o.get("MinSize", size)), int(o.get("MaxSize", size)), int(o.get("Threshold", "2")),
                             o.get("Context", "") if o.get("Context") in ("Applications", "MimeTypes") else "Other")))
    return d, subs, [p.strip() for p in g.get("Inherits", "").split(",") if p.strip()]


def chain(roots, inherits):
    """GTK's and Qt's order: a theme, then everything it inherits, then the next one; hicolor always last"""
    out = []
    def walk(t):
        if t == "hicolor" or t in out:
            return
        r = read(roots, t)
        if r is None:
            return
        out.append(t)
        for p in r[2]:
            walk(p)
    for t in inherits:
        walk(t)
    return out


def icons(d, sub):
    for f in sorted(os.listdir(os.path.join(d, sub))):
        n, e = os.path.splitext(f)
        if e in (".svg", ".png", ".xpm") and os.path.exists(os.path.join(d, sub, f)):
            yield n, f


def lists(c):
    """The icon cache's own order: name -> (where its list stands, [(folder, the 8 bytes)])"""
    u32 = lambda o: struct.unpack_from(">I", c, o)[0]
    text = lambda o: c[o:c.index(b"\0", o)].decode()
    top, dirs = u32(4), u32(8); folder = [text(u32(dirs + 4 + 4 * i)) for i in range(u32(dirs))]; out = {}
    for b in range(u32(top)):
        o = u32(top + 4 + 4 * b)
        while o != 0xffffffff:
            l = u32(o + 8)
            out[text(u32(o + 4))] = (l, [(folder[struct.unpack_from(">H", c, q)[0]], bytes(c[q:q + 8])) for q in range(l + 4, l + 4 + 8 * u32(l), 8)])
            o = u32(o)
    return out


def order(d):
    """name -> its folders as Qt goes through them: as in the theme's cache; without one that is newer than the folders, by name ({})"""
    f = os.path.join(d, "icon-theme.cache")
    try:
        t = os.stat(f).st_mtime_ns
        with open(f, "rb") as g:
            have = {n: [s for s, _ in l] for n, (_, l) in lists(g.read()).items()}
        return have if all(os.stat(os.path.join(d, s)).st_mtime_ns <= t for s in {s for l in have.values() for s in l} | {""}) else {}
    except (OSError, ValueError, struct.error):
        return {}


def cache(tmp, was):
    """Write the cache, then put each icon's folders in the order of the old theme. was: (name, folder here) -> (old theme, folder there)"""
    done = subprocess.run(["gtk-update-icon-cache", "-q", "-f", "-t", tmp], stderr=subprocess.DEVNULL).returncode
    if done or not os.path.isfile(os.path.join(tmp, "icon-theme.cache")):       # no icon in it, no file: then the long chain stays, and that is short enough without the packs
        return
    known = {d: order(d) for d in {d for d, _ in was.values()}}
    with open(os.path.join(tmp, "icon-theme.cache"), "r+b") as g:
        c = bytearray(g.read())
        for n, (at, l) in lists(c).items():
            def rank(e):
                d, s = was.get((n, e[0]), ("", e[0])); o = known.get(d, {}).get(n, [])
                return o.index(s) if s in o else len(o), s
            c[at + 4:at + 4 + 8 * len(l)] = b"".join(b for _, b in sorted(l, key=rank))
        g.seek(0); g.write(c)


def copy(a, b):
    with open(a, "rb") as f, open(b, "wb") as g:
        try:
            while os.copy_file_range(f.fileno(), g.fileno(), 1 << 24):
                pass
        except OSError:
            f.seek(0); g.seek(0); g.truncate(); shutil.copyfileobj(f, g)


def fold(d, subs, wanted, empty=True):
    """The wanted icons of one theme in as few folders as keep its order: [(key, {file name: where it is}, {name: (theme, folder)})]"""
    use = []; run = None; seen = set()
    for s, key in subs:
        new = [(n, f) for n, f in icons(d, s) if wanted(n, key)]; size = key[:-1]
        if not new and (size in seen or not empty):
            continue
        seen.add(size)      # GTK 4 orders the sizes by their first folder: that one stays even when it is empty
        if run != key:
            run = key; first = len(use); use.append((key, {}, {})); depth = {}
        for n in {n for n, _ in new}:       # the same name twice for one size: the second goes into a folder of its own, behind
            depth[n] = depth.get(n, -1) + 1
        for n, f in new:
            while first + depth[n] >= len(use):
                use.append((key, {}, {}))
            use[first + depth[n]][1][f] = os.path.join(d, s, f); use[first + depth[n]][2][n] = (d, s)
    return use


def plan(roots, own, inherits):
    """What the fallbacks must hold: ([one fold() per theme that has something to add], the fold() only Qt needs).
    That last one: for a name like syncthing-tray Qt also tries "syncthing", but then not in the folders of apps and file types. Papirus
    has the same pictures a second time under "Categories", and Qt finds them there although our own set has the app's icon."""
    d, subs, _ = read(roots, own); out = []; rest = []
    have = {n for s, _ in subs for n, _ in icons(d, s)}; plain = {n for s, k in subs if k[-1] == "Other" for n, _ in icons(d, s)}
    for t in chain(roots, inherits):
        if t == own:
            continue
        d, subs, _ = read(roots, t); use = fold(d, subs, lambda n, k: n not in have); here = {n for _, _, w in use for n in w}
        more = fold(d, subs, lambda n, k: k[-1] == "Other" and n in have and n not in plain, False)
        plain |= {n for k, _, w in use + more if k[-1] == "Other" for n in w}; rest += more
        if here:
            out.append(use); have |= here
    return out, rest


def build(out, use, parents, stamp, listed=True):
    """-> (names, folders). Not listed: GTK reads only the folders in "Directories", Qt every section; so GTK leaves this theme out"""
    tmp = out + ".nx-tmp"; subprocess.run(["rm", "-rf", "--", tmp], check=True); os.makedirs(tmp)
    subs = []; done = {}; dirs = {}
    for i, (key, files, _) in enumerate(use):
        s = f"{i:02d}-{key[0]}" + (f"@{key[1]}x" if key[1] != 1 else ""); subs.append((s, key))
        same = dirs.setdefault(tuple(sorted((f, os.path.realpath(p)) for f, p in files.items())), s)
        if same != s:       # the folders for @2x hold the same files
            os.symlink(same, os.path.join(tmp, s))
            continue
        os.mkdir(os.path.join(tmp, s))
        for f, p in files.items():
            q = os.path.realpath(p)
            if q in done:
                os.symlink(os.path.relpath(os.path.join(tmp, done[q]), os.path.join(tmp, s)), os.path.join(tmp, s, f))
            else:
                done[q] = os.path.join(s, f); copy(q, os.path.join(tmp, s, f))
    show = subs if listed else []
    idx = ["[Icon Theme]", "Name=" + os.path.basename(out), "Comment=Names the NexusOS icons lack, from Papirus and breeze (generated by NexusOS; do not edit)",
           "Hidden=true", "Inherits=" + parents, "Directories=" + ",".join(s for s, k in show if k[1] == 1), "ScaledDirectories=" + ",".join(s for s, k in show if k[1] != 1)]
    for s, key in subs:
        idx += ["", f"[{s}]"] + [f"{k}={v}" for k, v in zip(KEYS, key)]
    for name, text in (("index.theme", "\n".join(idx) + "\n"), (".stamp", stamp)):
        with open(os.path.join(tmp, name), "w") as f:
            f.write(text)
    cache(tmp, {(n, s): w for (s, _), (_, _, o) in zip(subs, use) for n, w in o.items()})
    put(out, tmp)
    return len({os.path.splitext(f)[0] for _, u, _ in use for f in u}), len(subs)


def put(out, tmp):
    old = out + ".nx-old"; subprocess.run(["rm", "-rf", "--", old], check=True)
    if os.path.lexists(out):
        os.rename(out, old)
    os.rename(tmp, out); subprocess.run(["rm", "-rf", "--", old], check=True)


def front(out, roots, own, parents, stamp):
    """Our own set under another name (links), with another Inherits line: its own brings Papirus and breeze back in."""
    d = read(roots, own)[0]; tmp = out + ".nx-tmp"; subprocess.run(["rm", "-rf", "--", tmp], check=True); os.makedirs(tmp)
    for e in os.listdir(d):
        if os.path.isdir(os.path.join(d, e)):
            os.symlink(os.path.join("..", own, e), os.path.join(tmp, e))
    with open(os.path.join(d, "index.theme"), encoding="utf-8") as f:
        idx = f.read().split("\n")
    idx = ["Name=" + os.path.basename(out) if l.startswith("Name=") else "Inherits=" + parents if l.startswith("Inherits=") else l for l in idx if not l.startswith("Hidden=")]
    idx.insert(idx.index("[Icon Theme]") + 1, "Hidden=true")
    for name, text in (("index.theme", "\n".join(idx)), (".stamp", stamp)):
        with open(os.path.join(tmp, name), "w") as f:
            f.write(text)
    cache(tmp, {(n, s): (d, s) for s, _ in read(roots, own)[1] for n, _ in icons(d, s)})
    put(out, tmp)


def stamp(roots, inherits, own):
    """changes when a pack is updated, removed or added"""
    out = []
    for t in chain(roots, inherits) + [own]:
        d = read(roots, t)[0]
        for p in (d, os.path.join(d, "index.theme"), os.path.join(d, "icon-theme.cache")):
            out.append(f"{p} {os.stat(p).st_mtime_ns if os.path.exists(p) else 0}")
    with open(os.path.abspath(__file__), "rb") as f:
        out.append(f"builder {hashlib.md5(f.read()).hexdigest()}")
    return "\n".join(out) + "\n"


def main():
    base, name = sys.argv[1:3]
    data = os.environ.get("XDG_DATA_DIRS") or "/usr/local/share:/usr/share"
    roots = [base, os.path.expanduser("~/.icons")] + [os.path.join(p, "icons") for p in data.split(":") if p]
    lock = open(os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), "nexus-icons-more.lock"), "w")
    fcntl.flock(lock, fcntl.LOCK_EX)
    todo = [(os.path.join(base, f"{name}-More-{m}"), own, inh.split(",")) for m, own, inh in (a.split("=") for a in sys.argv[3:])]
    if any(read(roots, own) is None for _, own, _ in todo):
        return 1
    look = lambda: "".join(stamp(roots, inh, own) for _, own, inh in todo)
    def fresh(out):
        try:
            with open(os.path.join(out, ".stamp")) as f:
                return f.read() == now
        except OSError:
            return False
    fronts = [(out.replace("-More-", "-Own-"), own) for out, own, _ in todo]
    # nexus-icons.path does not watch while we run: a pack that changed meanwhile is seen here
    for left in range(4, -1, -1):
        now = look()
        if all(fresh(out) for out, *_ in todo + fronts):
            return 0
        try:
            make(roots, todo, fronts, now)
        except OSError:     # files went away under us
            if not left or look() == now:
                raise
        if left and look() != now:
            time.sleep(3)
    if look() != now:
        print("NexusOS icons: the icon packs keep changing; the next run builds them again", file=sys.stderr)
    return 0


def make(roots, todo, fronts, now):
    made = []
    for (front_, _), (out, own, inh) in zip(fronts, todo):
        parts, rest = want = plan(roots, own, inh); parts = parts or [[]]
        names = [out if i == 0 else out.replace("-More-", f"-More{i + 1}-") for i in range(len(parts))] + [out.replace("-More-", "-Qt-")]
        same = next((o for o, w in made if w == want), None)
        for i, (o, use) in enumerate(zip(names, parts + [rest])):
            if same:        # light and dark need the same names today: one folder, two names
                tmp = o + ".nx-tmp"; subprocess.run(["rm", "-rf", "--", tmp], check=True)
                os.symlink(os.path.basename(same[i]), tmp); put(o, tmp)
                continue
            n, k = build(o, use, ",".join([os.path.basename(x) for x in names[i + 1:i + 2]] + ["hicolor"]), now, i < len(parts))
            print(f"NexusOS icons: {os.path.basename(o)}: {n} names in {k} folders")
        i = len(names)
        while os.path.lexists(o := out.replace("-More-", f"-More{i}-")):        # from a chain that was longer
            subprocess.run(["rm", "-rf", "--", o], check=True); i += 1
        front(front_, roots, own, os.path.basename(out) + ",hicolor", now); made.append((names, want))


if __name__ == "__main__":
    sys.exit(main())
