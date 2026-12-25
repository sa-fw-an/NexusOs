#!/usr/bin/env bash
# effects.sh lowpower|gamemode on|off   the owner takes window effects away, or gives them back
# effects.sh reduce off                 Reduced motion was switched off: motion comes back unless Game mode holds it
# effects.sh gamemode status            exit 0 while Game mode is on
#
# Blur and shadows are off while any owner holds them. Window animations are off only in Game mode and with Reduced
# motion: on battery windows and desktop swipes keep moving, as on every other system. Each owner keeps the blur and
# shadow values from before in $XDG_RUNTIME_DIR/nexus-<owner>.prev; they come back when the last owner lets go.
# Whether animations come back is worked out from the present state, never from an old value.
set -euo pipefail

dir=${XDG_RUNTIME_DIR:-/tmp}
settings=${XDG_CONFIG_HOME:-$HOME/.config}/hypr/custom/settings-ui.lua

# The runtime folder can outlive a login (lingering user services): a file from before this Hyprland started is no hold.
session=$dir/hypr/${HYPRLAND_INSTANCE_SIGNATURE:-}/hyprland.lock
held() { [ -s "$dir/nexus-$1.prev" ] && ! [ "$session" -nt "$dir/nexus-$1.prev" ]; }

if [ "$2" = status ]; then held "$1"; exit; fi

exec 9>"$dir/nexus-effects.lock"
flock -w 5 9

set_effects() { # blur and shadow, each true or false
    hyprctl eval "hl.config({ decoration = { blur = { enabled = $1 }, shadow = { enabled = $2 } } })" >/dev/null
}
set_motion() { hyprctl eval "hl.config({ animations = { enabled = $1 } })" >/dev/null; }
bool() { if [ "${1:-1}" = 0 ]; then echo false; else echo true; fi; }
reduced() { sed -n 's/^-- @state //p' "$settings" 2>/dev/null | jq -e '.options["animations.enabled"] == false' >/dev/null 2>&1; }
motion() { if held gamemode || reduced; then set_motion false; else set_motion true; fi; }

if [ "$1" = reduce ]; then
    if ! held gamemode; then set_motion true; fi
    exit
fi

mine=$dir/nexus-$1.prev
other=lowpower; if [ "$1" = lowpower ]; then other=gamemode; fi

if [ "$2" = on ]; then
    if ! held "$1"; then
        if held "$other"; then
            cat "$dir/nexus-$other.prev"
        else
            for key in decoration:blur:enabled decoration:shadow:enabled; do
                hyprctl getoption -j "$key" | jq -r 'if .bool == null then (.int // 1) elif .bool then 1 else 0 end'
            done | tr '\n' ' '
        fi > "$mine.tmp"
        mv -f "$mine.tmp" "$mine"
    fi
    set_effects false false
elif held "$1"; then
    if ! held "$other"; then
        read -r blur shadow _ < "$mine" || true
        set_effects "$(bool "$blur")" "$(bool "$shadow")"
    fi
    rm -f "$mine"
else
    rm -f "$mine"
    exit 0
fi
motion
