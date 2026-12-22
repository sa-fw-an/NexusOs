#!/usr/bin/env bash
# NexusOS: push the freshly generated Hyprland colours (~/.config/hypr/hyprland/colors.lua, written by matugen)
# (borders + hyprbars title bars) into the RUNNING compositor after a theme/wallpaper colour change. Hyprland's config autoreload is off and a
# reload is never used for this, so without this step borders and the hyprbars title
# bars kept the previous palette (e.g. dark title bars in light mode) until the next login.
# Only values are set (hl.config); rules in colors.lua (the pinned-window border rule) are not re-added.
F="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/hyprland/colors.lua"
[[ -f "$F" ]] && command -v hyprctl >/dev/null || exit 0
[[ -n "$HYPRLAND_INSTANCE_SIGNATURE" ]] || export HYPRLAND_INSTANCE_SIGNATURE=$(ls -t "${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr" 2>/dev/null | head -1)
val() { sed -nE "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*\"(rgba\([0-9a-fA-F]{8}\))\".*/\1/p" "$F" | head -1; }
A=$(val active_border); I=$(val inactive_border)  # misc.background_color stays the boot-splash colour (custom/general.lua)
BAR=$(val bar); TXT=$(val text); ICON=$(val icon); HOV=$(val hover); DNG=$(val danger)
for v in "$A" "$I" "$BAR" "$TXT" "$ICON" "$HOV" "$DNG"; do [[ -n "$v" ]] || { echo "hypr_live_colors: could not parse $F" >&2; exit 1; }; done
# Title bar: NEXUS_BAR_APPLY (defined once in ~/.config/hypr/custom/termbar.lua) recolours the bar and rebuilds its buttons.
LUA=$(cat <<LUAEOF
hl.config({ general = { col = { active_border = "$A", inactive_border = "$I" } } })
if NEXUS_BAR_APPLY then NEXUS_BAR_APPLY({ bar = "$BAR", text = "$TXT", icon = "$ICON", hover = "$HOV", danger = "$DNG" }) end
LUAEOF
)
hyprctl eval "$LUA" >/dev/null
