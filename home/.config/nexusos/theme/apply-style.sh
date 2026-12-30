#!/usr/bin/env bash
# apply-style.sh <style> [--force] [--quiet]
# apply the APP layer of a style (kitty, btop, fastfetch, GTK 3/4, Qt fonts, Hyprland look + hyprbars).
# Styles: nexusos (default, the standard look) | ink | terminal | glass | pastel | tiles | pixel
#         = the folders in ~/.config/nexusos/theme/styles/ (Omarchy-style packages: style.json + gtk.css).
# Contract: idempotent, atomic writes, exit 0 = applied (or already applied),
# 2 = unknown style, 1 = failed. Prints "changed <target>" lines. Never reloads Hyprland: hyprctl eval only.
# Colours are not touched here (apply-palette.sh); the shell's Theme service calls both.
set -uo pipefail
export PATH="$HOME/.local/bin:$PATH"
D="$(dirname "$(readlink -f "$0")")"
STATE="$HOME/.local/state/nexusos/theme"
STYLE="${1:-}"; shift || true
FORCE=""; QUIET=""
for a in "$@"; do case "$a" in --force) FORCE=1 ;; --quiet) QUIET=1 ;; esac; done
[[ -n "$STYLE" ]] || { echo "usage: apply-style.sh <style> [--force]" >&2; exit 2; }
[[ "$STYLE" =~ ^[a-z0-9_-]+$ && -f "$D/styles/$STYLE/style.json" ]] || { echo "apply-style: unknown style '$STYLE'" >&2; exit 2; }

mkdir -p "$STATE"
exec 7>"$STATE/.style.lock"; flock -w 30 7 || { echo "apply-style: could not take the style lock" >&2; exit 1; }

# fast no-op: same style, same package files, same fonts, same base files -> nothing to do
stamp() {
    { echo "$STYLE"; cat "$D/styles/$STYLE/"* "$D/nexus-style.py" 2>/dev/null
      jq -c '.appearance.fonts' "$HOME/.config/nexusos/config.json" 2>/dev/null
      stat -c '%n %Y %s' "$HOME/.config/hypr/custom/theme.lua" "$HOME/.config/kitty/kitty.conf" \
          "$HOME/.config/fastfetch/config.jsonc" "$HOME/.config/gtk-3.0/nexus.css" "$HOME/.config/gtk-4.0/nexus.css" \
          "$HOME/.config/btop/btop.conf" 2>/dev/null
      jq -c '.overrides // {}' "$HOME/.config/nexusos/theme.json" 2>/dev/null; } | sha1sum | cut -d' ' -f1
}
S=$(stamp)
if [[ -z "$FORCE" && -f "$STATE/style.stamp" && "$(<"$STATE/style.stamp")" == "$S" ]]; then
    [[ -n "$QUIET" ]] || echo "apply-style: $STYLE already applied"
    exit 0
fi

CHANGED=$(python3 "$D/nexus-style.py" "$STYLE") || { echo "apply-style: render failed" >&2; exit 1; }
sync
[[ -n "$QUIET" ]] || { [[ -n "$CHANGED" ]] && echo "$CHANGED"; }

FAILED=""
# the last call could not tell Hyprland (or never ran): the files are right already, so "changed" says nothing
RETRY=""; [[ -f "$STATE/style.stamp" ]] || RETRY=1
has() { grep -qx "changed $1" <<<"$CHANGED"; }

# Hyprland: live, never a reload. The persisted file is required by custom/rules.lua for the next login.
if has hypr || [[ -n "$FORCE$RETRY" ]]; then
    if [[ -d "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr" ]] && command -v hyprctl >/dev/null; then
        export HYPRLAND_INSTANCE_SIGNATURE=${HYPRLAND_INSTANCE_SIGNATURE:-$(ls -t "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr" | head -1)}
        # (a customised NexusOS style has a generated file like any other style)
        if grep -q '^NEXUS_STYLE = nil' "$HOME/.config/hypr/custom/theme.lua" 2>/dev/null; then LUA=$(python3 "$D/nexus-style.py" x --reset-lua)
        else LUA=$(<"$HOME/.config/hypr/custom/theme.lua"); fi
        # (a chunk must not start with "--": hyprctl would take the Lua comment for a flag)
        R=$(hyprctl eval "do end
$LUA" 2>&1); [[ "$R" == ok* ]] || { echo "apply-style: hyprctl eval failed: ${R:0:200}" >&2; FAILED=1; }
    fi
fi
# kitty re-reads its config on SIGUSR1 (Omarchy omarchy-restart-terminal); btop on SIGUSR2 (omarchy-restart-btop)
if has kitty || [[ -n "$FORCE" ]]; then pkill -SIGUSR1 -x kitty; fi
if has btop || [[ -n "$FORCE" ]]; then pkill -SIGUSR2 -x btop; fi
if has qt || [[ -n "$FORCE" ]]; then python3 "$D/nexus-qt.py" >/dev/null 2>&1; fi
# GTK: new windows read nexus.css; running GTK 4 apps reload their user CSS when gtk.css changes (touch, same bytes)
if has gtk3 || has gtk4; then
    for v in 3 4; do [[ -f "$HOME/.config/gtk-$v.0/gtk.css" ]] && touch "$HOME/.config/gtk-$v.0/gtk.css"; done
fi

printf '%s\n' "$STYLE" > "$STATE/style.current.tmp" && mv -f "$STATE/style.current.tmp" "$STATE/style.current"
if [[ -n "$FAILED" ]]; then rm -f "$STATE/style.stamp"; sync; exit 1; fi  # no stamp: the next call retries
stamp > "$STATE/style.stamp.tmp" && mv -f "$STATE/style.stamp.tmp" "$STATE/style.stamp"
sync
exit 0
