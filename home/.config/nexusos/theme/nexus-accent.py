#!/usr/bin/env python3
"""NexusOS: set GNOME's accent colour (org.gnome.desktop.interface accent-color) to the GNOME accent nearest the
palette's primary. Reads ~/.local/state/quickshell/user/generated/colors.json (written by switchwall for every
palette: auto / preset / custom accent). Grey palettes (Ink, Nord-like greys) map to "slate".
Usage: nexus-accent.py [--dry-run]   Writes only when the value changes."""
import colorsys, json, os, subprocess, sys
GNOME_HEX = {"blue": "#3584e4", "teal": "#2190a4", "green": "#3a944a", "yellow": "#c88800", "orange": "#ed5b00",
         "red": "#e62d42", "pink": "#d56199", "purple": "#9141ac"}
def hls(h):
    h = h.lstrip("#")[-6:]
    return colorsys.rgb_to_hls(*(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)))
def nearest(primary):
    hu, l, s = hls(primary)
    if s < 0.18 or l > 0.92 or l < 0.08:
        return "slate"
    deg = hu * 360  # GNOME accent families by hue range (yellow stops before yellow-greens like Everforest)
    for lo, hi, name in [(15, 35, "orange"), (35, 65, "yellow"), (65, 165, "green"), (165, 200, "teal"),
                         (200, 250, "blue"), (250, 300, "purple"), (300, 345, "pink")]:
        if lo <= deg < hi:
            return name
    return "red"
def main():
    p = os.path.expanduser("~/.local/state/quickshell/user/generated/colors.json")
    try:
        c = json.load(open(p))
        primary = c.get("primary_fixed_dim") or c["primary"]  # the same in light and dark, so the accent is too
    except Exception as e:
        print(f"nexus-accent: no palette ({e})", file=sys.stderr); return 1
    want = nearest(primary)
    if "--dry-run" in sys.argv:
        print(primary, want); return 0
    cur = subprocess.run(["gsettings", "get", "org.gnome.desktop.interface", "accent-color"], capture_output=True, text=True).stdout.strip().strip("'")
    if cur != want:
        subprocess.run(["gsettings", "set", "org.gnome.desktop.interface", "accent-color", want], check=False)
    return 0
if __name__ == "__main__":
    sys.exit(main())
