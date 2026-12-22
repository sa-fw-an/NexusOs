#!/usr/bin/env python3
"""Export the NexusOS pixel wordmark (nexus_wordmark.py) to every format.

    python3 brand.py [OUTDIR]          (default: ./out)

Writes, for both variants ("nexusos" = NEXUS + small OS, "nexus" = NEXUS):
  nexusos.svg / nexusos-<colour>.svg         crisp rects, shape-rendering crispEdges
  nexusos-<colour>-<1|2|4>x.png              transparent, 1x = 4 screen px per grid px
  nexusos.txt / nexusos.ansi                 half-block terminal art (1 cell = 1x2 px),
                                             .ansi uses palette colour 4 (follows the theme)
Colours come from the wallpaper-driven Material palette the shell uses
(~/.local/state/quickshell/user/generated/colors.json):
  accent = primary, light = on_surface (off-white in dark mode), dark = surface.
"""
import json, os, sys
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import nexus_wordmark as W

COLORS = os.path.expanduser("~/.local/state/quickshell/user/generated/colors.json")


def palette():
    pal = {}
    try:
        pal = json.load(open(COLORS))
    except Exception:
        pass
    return {
        "accent": pal.get("primary", "#c2c6d6"),
        "light": pal.get("on_surface", "#e4e2e3"),
        "dark": pal.get("surface", "#131315"),
    }


def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def runs(grid):
    """Merge horizontal pixel runs so the SVG stays small."""
    for y, row in enumerate(grid):
        x = 0
        while x < len(row):
            if row[x]:
                s = x
                while x < len(row) and row[x]:
                    x += 1
                yield s, y, x - s
            else:
                x += 1


def svg(grid, fill="currentColor"):
    h, w = len(grid), len(grid[0])
    rects = "".join(f'<rect x="{x}" y="{y}" width="{n}" height="1"/>' for x, y, n in runs(grid))
    return (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 {w} {h}" width="{w * 8}" height="{h * 8}" '
            f'shape-rendering="crispEdges"><title>NexusOS</title><g fill="{fill}">{rects}</g></svg>\n')


def png(grid, scale, colour):
    h, w = len(grid), len(grid[0])
    im = Image.new("RGBA", (w * scale, h * scale), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = rgb(colour) + (255,)
    for x, y, n in runs(grid):
        d.rectangle([x * scale, y * scale, (x + n) * scale - 1, (y + 1) * scale - 1], fill=c)
    return im


def blocks(grid):
    h = len(grid)
    g = grid + [[0] * len(grid[0])] if h % 2 else grid
    lines = []
    for y in range(0, len(g), 2):
        line = ""
        for t, b in zip(g[y], g[y + 1]):
            line += "█" if t and b else "▀" if t else "▄" if b else " "
        lines.append(line.rstrip())
    return lines


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else "out"
    os.makedirs(out, exist_ok=True)
    pal = palette()
    for variant in ("nexusos", "nexus"):
        grid = W.bitmap(variant)
        open(f"{out}/{variant}.svg", "w").write(svg(grid))
        for name, col in pal.items():
            open(f"{out}/{variant}-{name}.svg", "w").write(svg(grid, col))
            for k in (1, 2, 4):
                png(grid, 4 * k, col).save(f"{out}/{variant}-{name}-{k}x.png", optimize=True)
        lines = blocks(grid)
        open(f"{out}/{variant}.txt", "w").write("\n".join(lines) + "\n")
        open(f"{out}/{variant}.ansi", "w").write("".join(f"\x1b[0;34m{l}\x1b[0m\n" for l in lines))
    json.dump(pal, open(f"{out}/palette.json", "w"), indent=1)
    print("wrote", out, pal)


if __name__ == "__main__":
    main()
