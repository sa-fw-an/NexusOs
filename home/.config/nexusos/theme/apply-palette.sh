#!/usr/bin/env bash
# apply-palette.sh <palette> [--force] [--quiet]
# NexusOS: apply a colour palette to every app (kitty, btop, GTK 3/4, Qt, Hyprland borders + title bars, Brave,
# folder icons, the shell). Palettes: auto (from the wallpaper, Material You) | <preset id> from
# ~/.config/quickshell/nexus/scripts/colors/presets.json (nexusos catppuccin dracula rosepine nord gruvbox
# tokyonight everforest ink: fixed official hex values, no wallpaper analysis) | accent:#rrggbb.
# The single colour pipeline stays switchwall.sh -> matugen templates -> applycolor.sh -> apply-app-theme.sh;
# this is the stable entry point for the Settings picker / Theme service (scratchpad/themes/APP-HOOKS.md).
# Idempotent: a palette that is already active and rendered returns at once (exit 0, nothing written).
set -uo pipefail
export PATH="$HOME/.local/bin:$PATH"
D="$(dirname "$(readlink -f "$0")")"
CFG="$HOME/.config/nexusos/config.json"
COLORS="$HOME/.config/quickshell/nexus/scripts/colors"
GEN="$HOME/.local/state/quickshell/user/generated"
P="${1:-}"; shift || true
FORCE=""; QUIET=""
for a in "$@"; do case "$a" in --force) FORCE=1 ;; --quiet) QUIET=1 ;; esac; done
[[ -n "$P" ]] || { echo "usage: apply-palette.sh <auto|preset-id|accent:#rrggbb> [--force]" >&2; exit 2; }

case "$P" in
    auto) want_src=auto; want_preset=""; want_accent=""; args=(--auto) ;;
    accent:*) want_accent="${P#accent:}"; want_accent="#${want_accent#\#}"
        [[ "$want_accent" =~ ^#[0-9A-Fa-f]{6}$ ]] || { echo "apply-palette: bad accent '$P'" >&2; exit 2; }
        want_src=accent; want_preset=""; args=(--color "$want_accent") ;;
    *) python3 "$COLORS/preset_theme.py" list | grep -qx -- "$P" || { echo "apply-palette: unknown palette '$P'" >&2; exit 2; }
        want_src=preset; want_preset="$P"; want_accent=""; args=(--preset "$P") ;;
esac

IFS=$'\t' read -r cur_src cur_preset cur_accent < <(jq -r '[.appearance.palette.source // "auto", .appearance.palette.preset // "",
    .appearance.palette.accentColor // ""] | @tsv' "$CFG" 2>/dev/null)
if [[ -z "$FORCE" && "$cur_src" == "$want_src" && "$cur_preset" == "$want_preset" \
      && ( "$want_src" != accent || "${cur_accent,,}" == "${want_accent,,}" ) && -s "$GEN/colors.json" ]]; then
    python3 "$D/nexus-accent.py" >/dev/null 2>&1 || true   # GNOME accent-color = nearest accent to the palette primary
    [[ -n "$QUIET" ]] || echo "apply-palette: $P already applied"
    exit 0
fi

# switchwall takes its own lock (.switchwall.lock) and writes every app file atomically
"$COLORS/switchwall.sh" --noswitch "${args[@]}" >/dev/null 2>&1 || { echo "apply-palette: switchwall failed" >&2; exit 1; }
python3 "$D/nexus-btop.py" >/dev/null 2>&1 || true   # (also run by applycolor.sh; here in case terminal theming is off)
# a style that derives colours from the palette (Ink/Pixel hard shadow = on_surface) follows through NEXUS_BAR_APPLY
python3 "$D/nexus-accent.py" >/dev/null 2>&1 || true   # GNOME accent-color = nearest accent to the palette primary
sync
[[ -n "$QUIET" ]] || echo "apply-palette: $P applied"
exit 0
