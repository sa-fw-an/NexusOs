#!/usr/bin/env python3
"""NexusOS: build the "NexusOS" icon theme = Tela circle (vinceliuice, GPL-3.0) tinted from the wallpaper palette.

Layout (all under ~/.local/share/icons):
  NexusOS-Tela       static base: Tela circle apps/mimetypes/devices/folders + NexusOS aliases (deployed once)
  NexusOS-Tela-dark  static dark overrides for 16/22/24 actions/places/devices + symbolic (Tela's "-dark" recipe)
  NexusOS-Own-dark, NexusOS-Own-light     the static sets above by links, without their own Inherits line
  NexusOS-More-dark, NexusOS-More-light   the fallbacks in place of the chain through Papirus and breeze (More2: the second pack, NexusOS-Qt-*: only for Qt; nexus-icons-more.py):
                     the same pictures, but GTK 4 apps open in 0.8 to 1 instead of 3 seconds. `nexus-icons.py more` builds them again
                     when an icon pack changed (nexus-icons.path); missing or not built yet = the long chain, as before
  NexusOS            THIS script's output, regenerated on every wallpaper/colour change: only the ~150 base
                     files that carry Tela's accent #5294e2 (folders, a few apps/devices), recoloured, plus
                     the names that link to them, plus the NexusOS window-control glyphs.

The tint is derived only from the matugen *fixed* colours (primary_fixed_dim, on_primary_fixed_variant), so a
light/dark flip only has to swap the Inherits line (switchwall.sh icons_for_mode fast path).
Running programs keep the icons they have drawn for as long as the theme's NAME stays the same (GTK, Qt and QML all
cache by name or path). So every tint gets a name of its own: NexusOS-<mode>-<accent>, three links into NexusOS plus an
index. use() puts that name into gsettings (open GTK 3/4 apps change at once) and lists the tinted icons in
~/.local/state/quickshell/user/generated/icons.txt for the shells (shared-qml/ThemeIcons.qml); nexus-qt.py puts it into qt6ct.conf.
A new tint only rewrites the files that carry it (retint(), with the list of the last full build), so the icons change
together with the other colours; everything else is built when the base set or this script is newer.
Called by switchwall.sh as soon as the colours are there, and by apply-app-theme.sh; `nexus-icons.py use` only switches the name after a light/dark change (switchwall.sh).
Safe to delete the output directory; it is fully regenerated.
Env overrides (for testing): NEXUS_ICONS_COLORS, NEXUS_ICONS_BASE, NEXUS_ICONS_OUT, NEXUS_ICONS_MODE.
"""
import colorsys, fcntl, glob, json, os, re, shutil, subprocess, sys

HOME = os.path.expanduser("~")
COLORS = os.environ.get("NEXUS_ICONS_COLORS", os.path.join(HOME, ".local/state/quickshell/user/generated/colors.json"))
ICONS = os.path.join(HOME, ".local/share/icons")
BASE = os.environ.get("NEXUS_ICONS_BASE", os.path.join(ICONS, "NexusOS-Tela"))
OUT = os.environ.get("NEXUS_ICONS_OUT", os.path.join(ICONS, "NexusOS"))
LIST = os.environ.get("NEXUS_ICONS_LIST", os.path.join(HOME, ".local/state/quickshell/user/generated/icons.txt"))
OURS = re.compile(r"NexusOS(-(dark|light)(-[0-9a-f]{6})?)?")
ACCENT = re.compile("#5294e2", re.I)
PANEL_PALE = re.compile("#(?:dfdfdf|dedede)", re.I)
# mode-independent dirs that may carry the accent (16/places is monochrome in Tela, so it is left to the base)
SCAN = [("scalable/apps", "Applications", 64), ("scalable/places", "Places", 64),
        ("scalable/devices", "Devices", 64), ("scalable/mimetypes", "MimeTypes", 64), ("32/devices", "Devices", 32)]
INHERITS = {"dark": "NexusOS-Tela-dark,NexusOS-Tela,Papirus-Dark,breeze-dark,hicolor",
            "light": "NexusOS-Tela,Papirus,breeze,hicolor"}
OWN = {"dark": "NexusOS-Tela-dark", "light": "NexusOS-Tela"}   # holds every name of our set, stays in front of the fallback


def short(m):
    """The chain for the names programs use. The fixed names NexusOS-dark and -light keep the long one: the dock reads the folders by itself."""
    t = [f"{os.path.basename(OUT)}-{x}-{m}" for x in ("Own", "More")]
    ok = all(os.path.isfile(os.path.join(os.path.dirname(OUT), x, "icon-theme.cache")) for x in t)
    return ",".join(t + ["hicolor"]) if ok else INHERITS[m]


def more():
    """After a full build: look at the fallbacks too, not in the way of a wallpaper change (some seconds of work if a pack changed)."""
    subprocess.Popen([sys.executable, os.path.abspath(__file__), "more"], stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)


def build_more():
    """nexus-icons.py more: build the fallbacks again if an icon pack changed, then use them."""
    here = os.path.join(os.path.dirname(os.path.abspath(__file__)), "nexus-icons-more.py")
    if not os.path.isfile(here):
        return 1
    r = subprocess.run([sys.executable, here, os.path.dirname(OUT), os.path.basename(OUT)] + [f"{m}={OWN[m]}={INHERITS[m]}" for m in INHERITS]).returncode
    # the watcher for the icon packs: switched on once, needs systemd
    if os.path.isfile(os.path.join(HOME, ".config/systemd/user/nexus-icons.path")) and shutil.which("systemctl"):
        ctl = ["systemctl", "--user", "-q"]
        if subprocess.run(ctl + ["is-enabled", "nexus-icons.path"], stderr=subprocess.DEVNULL).returncode:
            subprocess.run(ctl + ["enable", "--now", "nexus-icons.path"], stderr=subprocess.DEVNULL)
    return r or subprocess.run([sys.executable, os.path.abspath(__file__), "use"]).returncode


def hex2rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def mix(a, b, t):
    ra, rb = hex2rgb(a), hex2rgb(b)
    return "#%02x%02x%02x" % tuple(round(x + (y - x) * t) for x, y in zip(ra, rb))


def mode():
    m = os.environ.get("NEXUS_ICONS_MODE")
    if m:
        return m
    out = subprocess.run(["gsettings", "get", "org.gnome.desktop.interface", "color-scheme"],
                         capture_output=True, text=True).stdout.strip().strip("'")
    return "light" if out == "prefer-light" else "dark"


def _put(dst, kind, val):
    """Replace one entry atomically (write beside, then rename) so readers never see it missing."""
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    if kind == "file":
        if os.path.isfile(dst) and not os.path.islink(dst):
            with open(dst, encoding="utf-8", errors="replace") as f:
                if f.read() == val:
                    return 0
        tmp = dst + ".nx-tmp"
        with open(tmp, "w") as f:
            f.write(val)
    else:
        if os.path.islink(dst) and os.readlink(dst) == val:
            return 0
        tmp = dst + ".nx-tmp"
        if os.path.lexists(tmp):
            os.remove(tmp)
        os.symlink(val, tmp)
    os.replace(tmp, dst)
    return 1


def apply(new, index_text):
    """Update OUT in place, never delete: long-running processes (Qt/Quickshell) cache resolved icon paths,
    so a path that existed once must keep resolving to a valid image. Stale entries become links to the
    icon of the same name in the base theme (or stay as they are) and simply drop out of index.theme."""
    if os.path.lexists(OUT) and not os.path.isdir(OUT):
        os.remove(OUT)
    os.makedirs(OUT, exist_ok=True)
    changed = sum(_put(os.path.join(OUT, rel), k, v) for rel, (k, v) in new.items())
    for dp, _, fs in os.walk(OUT):
        for fn in fs:
            p = os.path.join(dp, fn); rel = os.path.relpath(p, OUT)
            if rel in new or "/" not in rel or fn.endswith(".nx-tmp"):
                continue
            if os.path.exists(p):           # still a valid image: leave it alone
                continue
            parts = rel.split("/")
            alts = [rel, "/".join([parts[0].split("x")[0]] + parts[1:]), "/".join(["scalable"] + parts[1:])]
            for cand in (os.path.join(b, a) for a in alts for b in (BASE + "-dark", BASE)):
                if os.path.exists(cand):
                    changed += _put(p, "link", os.path.relpath(os.path.realpath(cand), dp))
                    break
    _put(os.path.join(OUT, "index.theme"), "file", index_text)
    return changed


def panel_sets():
    """Once per icon set: Tela draws its "panel" icons (status names such as audio-volume-muted) pale for a dark panel,
    and Qt apps take them inside windows too. The light set gets them in the grey of its other icons, the dark set
    keeps the pale originals as its own copy. A real folder (not a link) at <dark>/<size>/panel says it is done."""
    did = False
    for size in ("16", "22", "24"):
        src, dst = os.path.join(BASE, size, "panel"), os.path.join(BASE + "-dark", size, "panel")
        if not os.path.isdir(src) or (os.path.isdir(dst) and not os.path.islink(dst)):
            continue
        shutil.rmtree(dst + ".nx-tmp", ignore_errors=True)
        shutil.copytree(src, dst + ".nx-tmp", symlinks=True)
        for name in os.listdir(src):
            p = os.path.join(src, name)
            if name.endswith(".svg") and not os.path.islink(p):
                with open(p, encoding="utf-8", errors="replace") as f:
                    _put(p, "file", PANEL_PALE.sub("#565656", f.read()))
        if os.path.islink(dst):
            os.remove(dst)
        os.rename(dst + ".nx-tmp", dst)
        did = True
    if did:
        for t in (BASE, BASE + "-dark"):
            subprocess.run(["gtk-update-icon-cache", "-q", "-f", "-t", t], stderr=subprocess.DEVNULL)


def named_theme(name, inherits):
    """The icons of NexusOS under another name (links), with that mode's Inherits line."""
    d = os.path.join(os.path.dirname(OUT), name)
    with open(os.path.join(OUT, "index.theme"), encoding="utf-8") as f:
        idx = f.read().split("\n")
    tops = sorted({l[1:-1].split("/")[0] for l in idx if l.startswith("[") and "/" in l})
    for top in tops:
        _put(os.path.join(d, top), "link", os.path.join("..", os.path.basename(OUT), top))
    text = [f"Name={name}" if l.startswith("Name=") else "Inherits=" + inherits if l.startswith("Inherits=") else l for l in idx]
    _put(os.path.join(d, "index.theme"), "file", "\n".join(text))
    subprocess.run(["gtk-update-icon-cache", "-q", "-f", "-t", d], stderr=subprocess.DEVNULL)
    return d


def use(m):
    """Give the present tint its name in mode m and tell the programs that are running."""
    try:
        with open(os.path.join(OUT, ".accent")) as f:
            accent = f.read().strip()
        inherits = short(m)
    except (OSError, KeyError):
        return 1
    if not re.fullmatch(r"[0-9a-f]{6}", accent):
        return 1
    name = f"{os.path.basename(OUT)}-{m}-{accent}"
    d = named_theme(name, inherits)
    os.utime(d)
    tinted = []
    for sub in glob.glob(os.path.join(OUT, "scalable", "*")):
        for e in os.scandir(sub):       # a tinted file, or another name for one beside it
            if e.name.endswith(".svg") and (not e.is_symlink() or ("/" not in os.readlink(e.path) and os.path.exists(e.path))):
                tinted.append(os.path.relpath(e.path, OUT)[:-4])
    # the same name in two folders: apps before places before devices, as in index.theme
    order = {s: i for i, (s, _, _) in enumerate(SCAN)}
    tinted.sort(key=lambda t: (order.get(os.path.dirname(t), 99), t))
    _put(LIST, "file", "\n".join([d] + tinted) + "\n")
    get = lambda k: subprocess.run(["gsettings", "get", "org.gnome.desktop.interface", k], capture_output=True, text=True).stdout.strip().strip("'")
    now = get("icon-theme")
    if now != name and OURS.fullmatch(now):       # another theme chosen by the user stays
        subprocess.run(["gsettings", "set", "org.gnome.desktop.interface", "icon-theme", name], stderr=subprocess.DEVNULL)
    # the last few names stay: a program that has not looked yet still finds its icons
    old = sorted((x for x in glob.glob(OUT + "-*-*") if OURS.fullmatch(os.path.basename(x)) and x != d), key=os.path.getmtime)
    for x in old[:-5]:
        shutil.rmtree(x, ignore_errors=True)      # only links and an index inside
    return 0


def stamp():
    """What a full build was made from: the base set's folders and this script."""
    return [HOME, os.stat(os.path.realpath(__file__)).st_mtime_ns] + [
        os.stat(p).st_mtime_ns for p in [BASE, BASE + "-dark"] + [os.path.join(BASE, s) for s, _, _ in SCAN] if os.path.isdir(p)]


def retint(accent):
    """Only the colour is new: rewrite the files that carry it. False = a full build is needed."""
    try:
        with open(os.path.join(OUT, ".build")) as f:
            b = json.load(f)
        if b["stamp"] != stamp() or not b["files"] or not os.path.isfile(os.path.join(OUT, "index.theme")):
            return False
        for rel in b["files"]:
            with open(os.path.join(BASE, rel), encoding="utf-8", errors="replace") as f:
                _put(os.path.join(OUT, rel), "file", ACCENT.sub(accent, f.read()))
    except (OSError, ValueError, KeyError, TypeError):
        return False
    return True


def finish(c, accent, m):
    # the inherited set follows the mode here too, as after a full build
    with open(os.path.join(OUT, "index.theme"), encoding="utf-8") as f:
        idx = f.read()
    _put(os.path.join(OUT, "index.theme"), "file", re.sub(r"(?m)^Inherits=.*", "Inherits=" + INHERITS.get(m, INHERITS["dark"]), idx))
    _put(os.path.join(OUT, ".accent"), "file", accent.lstrip("#") + "\n")
    # switchwall.sh icons_for_mode compares this: same tint = a light/dark change only switches the name
    _put(os.path.join(OUT, ".nexus-tint"), "file", c["primary_fixed_dim"] + " " + c["on_primary_fixed_variant"])
    use(m)


def main():
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    lock = open(os.path.join(os.path.dirname(OUT), ".nexus-icons.lock"), "w")
    fcntl.flock(lock, fcntl.LOCK_EX)    # one at a time; who waited reads the newest colours below
    if sys.argv[1:2] == ["use"]:
        return use(mode())
    if not os.path.isfile(os.path.join(BASE, "index.theme")):
        print(f"NexusOS icons: base theme missing ({BASE}); nothing done", file=sys.stderr)
        return 1
    c = json.load(open(COLORS))
    # Tela's #5294e2 sits at tone ~60; the same tone from the wallpaper: 40 % of the way from tone 80 to tone 30
    accent = mix(c["primary_fixed_dim"], c["on_primary_fixed_variant"], 0.40)
    # an RGB mix loses chroma; give back 35 % so vivid wallpapers stay vivid (grey ones stay grey)
    h, l, s = colorsys.rgb_to_hls(*(v / 255 for v in hex2rgb(accent)))
    accent = "#%02x%02x%02x" % tuple(round(v * 255) for v in colorsys.hls_to_rgb(h, l, min(1.0, s * 1.35)))
    if retint(accent):
        finish(c, accent, mode())
        print(f"NexusOS icons: accent {accent}, only the colour is new")
        return 0
    panel_sets()
    built = stamp()     # after panel_sets(), which adds folders to the base
    new = {}  # relpath -> ("file", text) | ("link", target)
    dirs = []
    for sub, ctx, size in SCAN:
        src = os.path.join(BASE, sub)
        if not os.path.isdir(src):
            continue
        hit = set()
        for name in os.listdir(src):
            p = os.path.join(src, name)
            if os.path.islink(p) or not name.endswith(".svg"):
                continue
            with open(p, encoding="utf-8", errors="replace") as f:
                svg = f.read()
            if ACCENT.search(svg):
                new[f"{sub}/{name}"] = ("file", ACCENT.sub(accent, svg))
                hit.add(name)
        # every alias in the base that resolves to a recoloured file gets the same alias here
        for name in os.listdir(src):
            p = os.path.join(src, name)
            if os.path.islink(p):
                real = os.path.realpath(p)
                if os.path.dirname(real) == os.path.realpath(src) and os.path.basename(real) in hit:
                    new[f"{sub}/{name}"] = ("link", os.path.basename(real))
        # apps: shadow EVERY base app icon here too, so lookups that walk "NexusOS, hicolor, <Inherits>"
        # (the dock's index) or prefer hicolor never pick an app's own off-style hicolor icon
        if sub == "scalable/apps":
            rel = os.path.relpath(os.path.realpath(src), os.path.join(os.path.realpath(OUT), sub))
            for name in os.listdir(src):
                if name.endswith(".svg") and f"{sub}/{name}" not in new:
                    new[f"{sub}/{name}"] = ("link", os.path.join(rel, name))
        if any(k.startswith(sub + "/") for k in new):
            dirs.append((sub, ctx, size))

    # NexusOS window controls = the Settings header icons (Material Symbols close / open_in_full / close_fullscreen),
    # used by GTK/libadwaita header bars (window-*-symbolic). See ~/.config/nexusos/DESIGN.md "Windows".
    wc = {"window-close-symbolic": "M6.4 19 5 17.6l5.6-5.6L5 6.4 6.4 5l5.6 5.6L17.6 5 19 6.4 13.4 12l5.6 5.6-1.4 1.4-5.6-5.6z",
          "window-maximize-symbolic": "M3 21v-8h2v4.6L17.6 5H13V3h8v8h-2V6.4L6.4 19H11v2z",
          # Hyprland tells every app it is maximized, so GTK always shows "restore": draw it as open_in_full too
          "window-restore-symbolic": "M3 21v-8h2v4.6L17.6 5H13V3h8v8h-2V6.4L6.4 19H11v2z",
          "window-minimize-symbolic": "M5 13v-2h14v2z"}
    for n, path in wc.items():
        new[f"symbolic/actions/{n}.svg"] = ("file",
            '<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 24 24">'
            '<path fill="#2e3436" d="' + path + '"/></svg>\n')
    dirs.append(("symbolic/actions", "Actions", 16))

    m = mode()
    idx = ["[Icon Theme]", "Name=NexusOS",
           "Comment=Tela circle (vinceliuice, GPL-3.0) tinted from the wallpaper palette (generated by NexusOS; do not edit)",
           "Inherits=" + INHERITS.get(m, INHERITS["dark"]), "Example=folder",
           "Directories=" + ",".join(s for s, _, _ in dirs), ""]
    for s, ctx, n in dirs:
        if s.startswith("32/"):
            idx += [f"[{s}]", f"Context={ctx}", f"Size={n}", "Type=Fixed", ""]
        else:
            idx += [f"[{s}]", f"Context={ctx}", f"Size={n}", "MinSize=8", "MaxSize=512", "Type=Scalable", ""]
    changed = apply(new, "\n".join(idx))
    subprocess.run(["gtk-update-icon-cache", "-q", "-f", "-t", OUT], stderr=subprocess.DEVNULL)
    for k, inh in INHERITS.items():     # fixed names, for settings that are written once
        named_theme(f"{os.path.basename(OUT)}-{k}", inh)
    _put(os.path.join(OUT, ".build"), "file", json.dumps({"stamp": built, "files": sorted(
        r for r, (k, _) in new.items() if k == "file" and not r.startswith("symbolic/"))}))
    finish(c, accent, m)
    print(f"NexusOS icons: accent {accent} on Tela circle, {len(new)} entries ({changed} changed), mode {m}")
    more()
    return 0


if __name__ == "__main__":
    sys.exit(build_more() if sys.argv[1:2] == ["more"] else main())
