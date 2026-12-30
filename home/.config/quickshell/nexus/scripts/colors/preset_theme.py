#!/usr/bin/env python3
"""NexusOS colour presets (scripts/colors/presets.json) for switchwall.sh.

A preset is fed through the same pipeline as wallpaper colours:
  seed  : print the preset's seed colour (matugen/material generation start from it)
  json  : stdin = `matugen color hex <seed> --dry-run -j hex -m <mode>` dump; stdout = the dump with the
          preset's fixed surfaces/text/accents written into every role -> `matugen json <file>` renders
          all templates (shell colors.json, GTK, Hyprland, hyprlock, fuzzel, ...) from it
  scss  : stdin = generate_colors_material.py output (material_colors.scss); stdout = the same with the
          preset's roles and its own terminal palette (kitty / terminal sequences via applycolor.sh)
  list  : print the preset ids
Material presets ("material": true) only provide the seed: their dump/scss pass through unchanged.
"""
import argparse
import json
import os
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
PRESETS = os.path.join(HERE, "presets.json")


def load(pid):
    with open(PRESETS) as f:
        data = json.load(f)
    for p in data["presets"]:
        if p["id"] == pid:
            return p
    sys.exit(f"preset_theme: unknown preset '{pid}'")


def rgb(h):
    h = h.lstrip("#")
    return [int(h[i:i + 2], 16) for i in (0, 2, 4)]


def hexc(c):
    return "#{:02x}{:02x}{:02x}".format(*[max(0, min(255, round(v))) for v in c])


def mix(a, b, t):
    """a -> b by t (0 = a, 1 = b)"""
    ca, cb = rgb(a), rgb(b)
    return hexc([ca[i] + (cb[i] - ca[i]) * t for i in range(3)])


def lum(h):
    def ch(v):
        v /= 255
        return v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4
    r, g, b = rgb(h)
    return 0.2126 * ch(r) + 0.7152 * ch(g) + 0.0722 * ch(b)


def contrast(a, b):
    la, lb = sorted((lum(a), lum(b)), reverse=True)
    return (la + 0.05) / (lb + 0.05)


def on(colour, dark_ink, light_ink):
    """readable text colour on `colour`"""
    return dark_ink if contrast(colour, dark_ink) >= contrast(colour, light_ink) else light_ink


def readable(c, bg, toward, target):
    """c moved toward `toward` until it reaches `target` contrast on bg (secondary text uses outline)"""
    t = 0.0
    while contrast(c if t == 0 else mix(c, toward, t), bg) < target and t < 0.9:
        t += 0.05
    return c if t == 0 else mix(c, toward, t)


def roles(p, mode):
    """Material role -> hex for one mode of a preset"""
    v = p[mode]
    dk, lt = p["dark"], p["light"]
    is_dark = mode == "dark"
    dark_ink = dk["lowest"]           # darkest neutral of the preset
    light_ink = lt["lowest"] if lum(lt["lowest"]) > 0.6 else "#ffffff"
    bg, s0, s1 = v["bg"], v["s0"], v["s1"]
    r = {
        "background": bg, "on_background": v["fg"],
        "surface": bg, "on_surface": v["fg"],
        "surface_dim": v["lowest"] if is_dark else mix(bg, s0, 0.6),
        "surface_bright": s1 if is_dark else v["lowest"],
        "surface_container_lowest": v["lowest"],
        "surface_container_low": mix(bg, s0, 0.35),
        "surface_container": mix(bg, s0, 0.65),
        "surface_container_high": s0,
        "surface_container_highest": s1,
        "surface_variant": s1, "on_surface_variant": readable(v["fg2"], bg, v["fg"], 4.5),
        "inverse_surface": v["fg"], "inverse_on_surface": bg,
        "outline": readable(v["outline"], bg, v["fg"], 4.0), "outline_variant": mix(s1, v["outline"], 0.35),
        "shadow": "#000000", "scrim": "#000000",
        "surface_tint": v["primary"], "source_color": v["primary"],
        "inverse_primary": (lt if is_dark else dk)["primary"],
    }
    if not is_dark:
        # calm tonal light mode: containers carry a breath of the accent (like Material light surfaces)
        for k in ("surface_dim", "surface_container_low", "surface_container", "surface_container_high",
                  "surface_container_highest", "surface_variant"):
            r[k] = mix(r[k], v["primary"], 0.06)
    for name in ("primary", "secondary", "tertiary", "error"):
        c = v[name]
        r[name] = c
        r[f"on_{name}"] = on(c, dark_ink, light_ink)
        cont = mix(c, bg, 0.7) if is_dark else mix(c, "#ffffff" if lum(bg) > 0.5 else bg, 0.72)
        if contrast(cont, bg) < 1.15:  # monochrome presets: keep containers visible against the surface
            cont = mix(c, bg, 0.45) if is_dark else mix(c, bg, 0.75)
        r[f"{name}_container"] = cont
        r[f"on_{name}_container"] = mix(c, v["fg"], 0.35) if is_dark else mix(c, "#000000", 0.45)
        if contrast(r[f"on_{name}_container"], cont) < 4.5:
            r[f"on_{name}_container"] = on(cont, v["fg"] if not is_dark else bg, v["fg"] if is_dark else bg)
        if name != "error":
            # fixed roles are the same in both modes (the icon theme tint uses them)
            f = dk[name]
            r[f"{name}_fixed"] = mix(f, "#ffffff", 0.55)
            r[f"{name}_fixed_dim"] = f
            r[f"on_{name}_fixed"] = mix(f, "#000000", 0.82)
            r[f"on_{name}_fixed_variant"] = mix(f, "#000000", 0.6)
    # contrast pass (text >= 4.5:1 on the surfaces it is used on)
    ink = "#ffffff" if is_dark else "#000000"
    worst = r["surface_container_highest"]
    for k in ("on_surface", "on_background", "on_surface_variant", "outline"):
        r[k] = readable(r[k], worst, ink, 4.5)
    for name in ("primary", "secondary", "tertiary", "error"):
        r[name] = readable(r[name], worst, ink, 4.5)  # links, values and error messages are written in the accents
        r[f"on_{name}"] = on(r[name], dark_ink, light_ink)
        if contrast(r[f"on_{name}"], r[name]) < 5.4:  # move the accent away from its text colour a little; 5.4 (5.6 on containers) leaves 4.5 under the pointer
            away = "#000000" if lum(r[f"on_{name}"]) > 0.5 else "#ffffff"
            r[name] = readable(r[name], r[f"on_{name}"], away, 5.4)
        r[f"on_{name}_container"] = readable(r[f"on_{name}_container"], r[f"{name}_container"], ink, 5.6)
    return r


def snake_to_camel(s):
    return re.sub(r"_([a-z])", lambda m: m.group(1).upper(), s)


def cmd_json(p, mode, image):
    dump = json.load(sys.stdin)
    if image:
        dump["image"] = image
    dump["mode"] = mode
    dump["is_dark_mode"] = mode == "dark"
    if not p.get("material"):
        colours = dump.get("colors", {})
        for role, val in roles(p, mode).items():
            entry = colours.setdefault(role, {})
            for k in ("dark", "light", "default"):
                entry[k] = {"color": val}
    json.dump(dump, sys.stdout)


def cmd_scss(p, mode, term_mode):
    lines = sys.stdin.read().splitlines()
    over = {}
    if not p.get("material"):
        over = {snake_to_camel(k): v for k, v in roles(p, mode).items()}
        t = p[term_mode].get("term")
        if t:
            a = t["ansi"]
            over.update({f"term{i}": a[i] for i in range(16)})
            over["term0"] = t["bg"]
            over["term7"] = t["fg"]
            over["termBlack"] = a[0]
    out = []
    for line in lines:
        m = re.match(r"^\$([A-Za-z0-9_]+): (.*);$", line)
        if m and m.group(1) in over:
            line = f"${m.group(1)}: {over[m.group(1)].upper()};"
        out.append(line)
    print("\n".join(out))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("cmd", choices=["seed", "json", "scss", "list"])
    ap.add_argument("--preset", default="")
    ap.add_argument("--mode", choices=["dark", "light"], default="dark")
    ap.add_argument("--term-mode", choices=["dark", "light"], default=None)
    ap.add_argument("--image", default="")
    a = ap.parse_args()
    if a.cmd == "list":
        with open(PRESETS) as f:
            print("\n".join(p["id"] for p in json.load(f)["presets"]))
        return
    p = load(a.preset)
    if a.cmd == "seed":
        print(p.get("seed") or p[a.mode]["primary"])
    elif a.cmd == "json":
        cmd_json(p, a.mode, a.image)
    else:
        cmd_scss(p, a.mode, a.term_mode or a.mode)


if __name__ == "__main__":
    main()
