#!/usr/bin/env python3
# NexusOS pixel mark for fastfetch: a 32x32 cookie (scalloped circle, like the desktop clock) in ANSI blue (34)
# with an "N" in bright white (97), drawn with half blocks (2 pixels per cell) -> 32 columns x 14 rows.
# ANSI colours follow the kitty theme, so the mark follows light/dark and the wallpaper palette.
import math, os
S, R, A, LOBES = 32, 14.6, 0.85, 12
H = 28          # pixel rows: terminal half-block pixels are ~1.15x taller than wide, so 28 rows look square
def cookie(x, y):
    dx, dy = x + 0.5 - S / 2, (y + 0.5 - H / 2) * S / H
    return math.hypot(dx, dy) <= R + A * math.cos(LOBES * (math.atan2(dy, dx) + math.pi / 2))
def n(x, y):
    y = (y + 0.5) * S / H - 0.5          # same aspect correction for the letter
    if not (8.5 <= y <= 22.5): return False
    if 10 <= x <= 12 or 19 <= x <= 21: return True
    d = 11.0 + (y - 9) * 9.0 / 13.0         # diagonal from the top of the left stem to the bottom of the right one
    return abs(x - d) <= 1.6 and 12 <= x <= 19
px = [[("n" if n(x, y) else "t") if cookie(x, y) else None for x in range(S)] for y in range(H)]
FG = {"t": "34", "n": "97"}; BG = {"t": "44", "n": "107"}
out = []
for row in range(0, H, 2):
    line = ""
    for x in range(S):
        t, b = px[row][x], px[row + 1][x]
        if t is None and b is None: line += "\x1b[0m "
        elif t == b: line += f"\x1b[0;{FG[t]}m█"
        elif t is None: line += f"\x1b[0;{FG[b]}m▄"
        elif b is None: line += f"\x1b[0;{FG[t]}m▀"
        else: line += f"\x1b[0;{FG[t]};{BG[b]}m▀"
    out.append(line + "\x1b[0m")
open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "nexus-pixel.txt"), "w").write("\n".join(out) + "\n")
if __name__ == "__main__" and os.environ.get("PREVIEW"):
    for y in range(H): print("".join({"t": "#", "n": ".", None: " "}[c] for c in px[y]))
