#!/usr/bin/env bash
# effects.sh lowpower|gamemode on|off: window blur, shadows and animations off, or back to what they were.
# Both owners can hold them off at the same time. Each keeps the earlier values in $XDG_RUNTIME_DIR/nexus-<owner>.prev,
# and the effects come back only when the last owner lets go.
set -euo pipefail

dir=${XDG_RUNTIME_DIR:-/tmp}
mine=$dir/nexus-$1.prev
if [ "$1" = gamemode ]; then other=$dir/nexus-lowpower.prev; else other=$dir/nexus-gamemode.prev; fi

exec 9>"$dir/nexus-effects.lock"
flock -w 5 9

set_effects() { # blur shadow animations, each true or false
    hyprctl eval "hl.config({ decoration = { blur = { enabled = $1 }, shadow = { enabled = $2 } }, animations = { enabled = $3 } })" >/dev/null
}
bool() { if [ "${1:-1}" = 0 ]; then echo false; else echo true; fi; }

if [ "$2" = on ]; then
    if [ ! -s "$mine" ]; then
        if [ -s "$other" ]; then
            cat "$other"
        else
            for key in decoration:blur:enabled decoration:shadow:enabled animations:enabled; do
                hyprctl getoption -j "$key" | jq -r 'if .bool == null then (.int // 1) elif .bool then 1 else 0 end'
            done | tr '\n' ' '
        fi > "$mine.tmp"
        mv -f "$mine.tmp" "$mine"
    fi
    set_effects false false false
elif [ -f "$mine" ]; then
    if [ ! -s "$other" ]; then
        read -r blur shadow animations < "$mine" || true
        set_effects "$(bool "$blur")" "$(bool "$shadow")" "$(bool "$animations")"
    fi
    rm -f "$mine"
fi
