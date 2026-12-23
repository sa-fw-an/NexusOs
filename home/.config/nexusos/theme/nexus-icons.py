#!/usr/bin/env python3
"""NexusOS: build the "NexusOS" icon theme = Tela circle (vinceliuice, GPL-3.0) tinted from the wallpaper palette.

Layout (all under ~/.local/share/icons):
  NexusOS-Tela       static base: Tela circle apps/mimetypes/devices/folders + NexusOS aliases (deployed once)
  NexusOS-Tela-dark  static dark overrides for 16/22/24 actions/places/devices + symbolic (Tela's "-dark" recipe)
  NexusOS            THIS script's output, regenerated on every wallpaper/colour change: only the ~150 base
                     files that carry Tela's accent #5294e2 (folders, a few apps/devices), recoloured, plus
                     the names that link to them, plus the NexusOS window-control glyphs.

The tint is derived only from the matugen *fixed* colours (primary_fixed_dim, on_primary_fixed_variant), so a
light/dark flip only has to swap the Inherits line (switchwall.sh icons_for_mode fast path).
Called by apply-app-theme.sh. Safe to delete the output directory; it is fully regenerated.
Env overrides (for testing): NEXUS_ICONS_COLORS, NEXUS_ICONS_BASE, NEXUS_ICONS_OUT, NEXUS_ICONS_MODE.
"""
import colorsys, json, os, re, shutil, subprocess, sys

HOME = os.path.expanduser("~")
COLORS = os.environ.get("NEXUS_ICONS_COLORS", os.path.join(HOME, ".local/state/quickshell/user/generated/colors.json"))
ICONS = os.path.join(HOME, ".local/share/icons")
BASE = os.environ.get("NEXUS_ICONS_BASE", os.path.join(ICONS, "NexusOS-Tela"))
OUT = os.environ.get("NEXUS_ICONS_OUT", os.path.join(ICONS, "NexusOS"))
ACCENT = re.compile("#5294e2", re.I)
PANEL_PALE = re.compile("#(?:dfdfdf|dedede)", re.I)
# mode-independent dirs that may carry the accent (16/places is monochrome in Tela, so it is left to the base)
SCAN = [("scalable/apps", "Applications", 64), ("scalable/places", "Places", 64),
        ("scalable/devices", "Devices", 64), ("scalable/mimetypes", "MimeTypes", 64), ("32/devices", "Devices", 32)]
INHERITS = {"dark": "NexusOS-Tela-dark,NexusOS-Tela,Papirus-Dark,breeze-dark,hicolor",
            "light": "NexusOS-Tela,Papirus,breeze,hicolor"}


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


def mode_themes(idx, dirs):
    """NexusOS-light and NexusOS-dark: the same icons (links into NexusOS), each with its mode's Inherits line.
    A Qt app reads a theme name's index only once, so running apps follow a light/dark switch only when the name
    changes: nexus-qt.py puts the right one of the two into qt6ct.conf. GTK and the shells keep using NexusOS."""
    for m, inh in INHERITS.items():
        d = OUT + "-" + m
        for top in sorted({s.split("/")[0] for s, _, _ in dirs}):
            _put(os.path.join(d, top), "link", os.path.join("..", os.path.basename(OUT), top))
        text = [f"Name=NexusOS ({m})" if l.startswith("Name=") else "Inherits=" + inh if l.startswith("Inherits=") else l for l in idx]
        _put(os.path.join(d, "index.theme"), "file", "\n".join(text))
        subprocess.run(["gtk-update-icon-cache", "-q", "-f", "-t", d], stderr=subprocess.DEVNULL)


def main():
    if not os.path.isfile(os.path.join(BASE, "index.theme")):
        print(f"NexusOS icons: base theme missing ({BASE}); nothing done", file=sys.stderr)
        return 1
    panel_sets()
    c = json.load(open(COLORS))
    # Tela's #5294e2 sits at tone ~60; the same tone from the wallpaper: 40 % of the way from tone 80 to tone 30
    accent = mix(c["primary_fixed_dim"], c["on_primary_fixed_variant"], 0.40)
    # an RGB mix loses chroma; give back 35 % so vivid wallpapers stay vivid (grey ones stay grey)
    h, l, s = colorsys.rgb_to_hls(*(v / 255 for v in hex2rgb(accent)))
    accent = "#%02x%02x%02x" % tuple(round(v * 255) for v in colorsys.hls_to_rgb(h, l, min(1.0, s * 1.35)))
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
    mode_themes(idx, dirs)
    print(f"NexusOS icons: accent {accent} on Tela circle, {len(new)} entries ({changed} changed), mode {m}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
