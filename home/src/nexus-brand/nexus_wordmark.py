"""NexusOS pixel wordmark: the master definition.

Every glyph is hand-built on a pixel grid ('#' = pixel). Shared design rules,
which make the face ours:
  * cap height 17 px, stems 3 px, arms 2 px, 2 px letter gap
  * the "NexusOS cut": every glyph loses a 3-pixel stair at its top-left and
    bottom-right corner, so all letters lean forward along the same diagonal
  * diagonals (N, X) step in clean 2-row stairs, never single-pixel jaggies
  * the X carries the "node": a 1 x 4 px window where the strokes cross
  * pixel serifs: 1 px drop at the end of the E/S arms, a 1 px tooth under
    the E's middle arm, a tail on the U's right stem
  * a small 8 px "OS" sits on the baseline after the S (the NexusOS variant)

Import it (BIG, SMALL, layout(), bitmap()) or run brand.py to export SVG / PNG /
terminal block art.
"""

BIG = {
    "N": [
        "..#.....###",
        ".###....###",
        "####....###",
        "#####...###",
        "#####...###",
        "######..###",
        "######..###",
        "###.###.###",
        "###.###.###",
        "###..######",
        "###..######",
        "###...#####",
        "###...#####",
        "###....####",
        "###....####",
        "###.....##.",
        "###.....#..",
    ],
    "E": [
        "..#######",
        ".########",
        "###.....#",
        "###......",
        "###......",
        "###......",
        "###......",
        "#######..",
        "#######..",
        "###...#..",
        "###......",
        "###......",
        "###......",
        "###......",
        "###.....#",
        "########.",
        "#######..",
    ],
    "X": [
        "..#.....###",
        ".###...###.",
        ".###...###.",
        "..###.###..",
        "..###.###..",
        "...#####...",
        "...##.##...",
        "...##.##...",
        "...##.##...",
        "...##.##...",
        "...#####...",
        "..###.###..",
        "..###.###..",
        ".###...###.",
        ".###...###.",
        "###.....##.",
        "###.....#..",
    ],
    "U": [
        "..#.....###",
        ".##.....###",
        "###.....###",
        "###.....###",
        "###.....###",
        "###.....###",
        "###.....###",
        "###.....###",
        "###.....###",
        "###.....###",
        "###.....###",
        "###.....###",
        "###.....###",
        "####...####",
        "###########",
        ".##########",
        "..#######.#",
    ],
    "S": [
        "..#######",
        ".########",
        "###.....#",
        "###......",
        "###......",
        "###......",
        "###......",
        "########.",
        ".########",
        "......###",
        "......###",
        "......###",
        "......###",
        "......###",
        "#.....###",
        "########.",
        "#######..",
    ],
}

SMALL = {
    "O": [
        "..####",
        ".#####",
        "##..##",
        "##..##",
        "##..##",
        "##..##",
        "#####.",
        "####..",
    ],
    "S": [
        "..####",
        ".#####",
        "##....",
        "#####.",
        ".#####",
        "....##",
        "#####.",
        "####..",
    ],
}

CAP = 17
GAP = 2
OS_GAP = 3


def layout(variant="nexusos"):
    """Return (width, height, pixels) where pixels is a sorted list of (x, y)."""
    px = []
    x = 0
    for i, ch in enumerate("NEXUS"):
        g = BIG[ch]
        for y, row in enumerate(g):
            for gx, c in enumerate(row):
                if c == "#":
                    px.append((x + gx, y))
        x += len(g[0]) + GAP
    x -= GAP
    if variant == "nexusos":
        x += OS_GAP
        for ch in "OS":
            g = SMALL[ch]
            top = CAP - len(g)
            for y, row in enumerate(g):
                for gx, c in enumerate(row):
                    if c == "#":
                        px.append((x + gx, top + y))
            x += len(g[0]) + 1
        x -= 1
    return x, CAP, sorted(px)


def bitmap(variant="nexusos"):
    w, h, px = layout(variant)
    grid = [[0] * w for _ in range(h)]
    for x, y in px:
        grid[y][x] = 1
    return grid


if __name__ == "__main__":
    for row in bitmap():
        print("".join("#" if c else "." for c in row))
