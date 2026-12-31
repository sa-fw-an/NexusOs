#!/usr/bin/env bash
# NexusOS capture toolbar backend. Called by CaptureBar.qml after the toolbar has closed.
#   capture.sh shot <screen|window|active> <folder|clipboard> [output name] [window address]
#   capture.sh pick                      click a window: prints its address (Esc prints nothing)
#   capture.sh record screen <sound 0|1> [screen name]
#   (areas are picked in the shell's area selector; the timer is flow/CaptureFlow.qml)
#   capture.sh dry <same args as shot>   prints the plan only (IPC test, nothing captured)
#   kind "active" = the focused window at once (GNOME Alt+Print); CAPTURE_NOWAIT=1 skips the toolbar fade wait
#   (the Print keys call this too, so they save + copy + notify like GNOME instead of a silent clipboard copy)
# macOS Screenshot behaviour: pick the window first, then the timer, then the grab;
# the file is saved to the folder from Settings, else Pictures/Screenshots (or only the clipboard) and a notification with the image opens it.
# Window picking = slurp -r over the visible windows (`hyprctl clients`), the Hyprland-wiki grimblast approach.
# Recording reuses scripts/videos/record.sh (wf-recorder; running it again stops the recording).
set -u
op=$1; shift
# nothing is captured from a locked screen, whoever asks (no answer = locked)
[ "$op" = dry ] || [[ $(timeout 2 hyprctl -j locked 2>/dev/null) == *false* ]] || exit 1
[ "${CAPTURE_NOWAIT:-0}" = 1 ] || sleep 0.35 # let the toolbar fade out so it is not in the picture

# "x,y wxh address" for every window on a visible desktop, title bar included. The compositor draws that bar above
# the window's own area; custom/termbar.lua tags the windows that have none (nx-nobar, nx-csd). z = stacking order:
# hyprctl lists the windows from the bottom up.
JQ='def bar: if .fullscreen == 2 or any(.tags[]?; test("^nx-(nobar|csd)[*]?$")) then 0 else $bar end;
    def box($m): .monitor as $i | ([$m[] | select(.id == $i) | .y][0] // 0) as $top
        | ([bar, (.at[1] - $top)] | min | if . < 0 then 0 else . end) as $b
        | { x: .at[0], y: (.at[1] - $b), w: .size[0], h: (.size[1] + $b) };
    def geo: "\(.x),\(.y) \(.w)x\(.h)";
    ([$m[].activeWorkspace.id]) as $ws
    | [.[] | select(.mapped and (.hidden | not) and (.pinned or (.workspace.id as $w | $ws | index($w) != null)))]
    | to_entries | map(.value + { z: .key })'
winjq() { # extra jq program, applied to the visible windows
    hyprctl clients -j | jq -r --argjson m "$(hyprctl monitors -j)" --arg a "${2:-}" \
        --argjson bar "$(hyprctl getoption plugin:hyprbars:bar_height -j 2>/dev/null | jq '.int // 0' 2>/dev/null || echo 0)" "$JQ | $1"
}
# free NAME: NAME.png, or NAME-2.png and so on: a second picture in the same second must not replace the first
free() {
    local f=$1.png n=2
    until (set -C; : > "$f") 2>/dev/null; do
        [ -e "$f" ] || return 1 # the folder can't be written
        f=$1-$n.png; n=$((n + 1))
    done
    printf %s "$f"
}
windows() { winjq '.[] | "\(box($m) | geo) \(.address)"'; }
pick() {
    command -v slurp >/dev/null || { notify-send -u critical -a Screenshot "Screenshot failed" "slurp isn't installed."; return 1; }
    windows | slurp -r -f '%l'
}

grab_window() { # address file: the window with its title bar; when another window lies over it, the window alone
    local id geo covered
    IFS=$'\t' read -r id covered geo < <(winjq '. as $all | .[] | select(.address == $a) | . as $w | box($m) as $r
        | [ .stableId,
            ([ $all[] | select(.address != $w.address and .monitor == $w.monitor)
                | select(.pinned or (.floating and ($w.floating | not)) or (.floating == $w.floating and .z > $w.z))
                | box($m) | select(.x < $r.x + $r.w and .x + .w > $r.x and .y < $r.y + $r.h and .y + .h > $r.y) ] | length),
            ($r | geo) ] | @tsv' "$1")
    [ -n "${geo:-}" ] || return 1
    # grim -T copies one window from the compositor: nothing on top of it, but no title bar either
    if [ "$covered" -gt 0 ]; then grim -T "$id" "$2" 2>/dev/null && return 0; fi
    grim -g "$geo" "$2"
}

case "$op" in
pick) pick; exit 0 ;;
shot|dry)
    kind=$1; dest=$2; scr=${3:-}; addr=${4:-}
    [[ $scr =~ ^[0-9]+$ ]] && scr="" # the Print keys still pass "0", once the delay
    [ -n "$scr" ] || scr=$(hyprctl monitors -j | jq -r '.[] | select(.focused) | .name')
    # Settings > Desktop > "Save screenshots to", the folder the area selector uses too; empty = Pictures/Screenshots
    IFS= read -r dir < <(jq -r '.screenSnip.savePath // empty' "$HOME/.config/nexusos/config.json" 2>/dev/null) || dir=""
    case "$dir" in '~'|'~/'*) dir=$HOME${dir#\~} ;; esac
    [ -n "$dir" ] || dir="$(xdg-user-dir PICTURES 2>/dev/null || echo "$HOME/Pictures")/Screenshots"
    if [ "$op" = dry ]; then echo "kind=$kind dest=$dest output=$scr dir=$dir windows=$(windows | wc -l)"; exit 0; fi
    case "$kind" in
        window) [ -n "$addr" ] || addr=$(pick); [ -n "$addr" ] || exit 0 ;;
        active) addr=$(hyprctl activewindow -j | jq -r '.address // empty') # no window: whole screen
                [ -n "$addr" ] || scr=$(hyprctl monitors -j | jq -r '.[] | select(.focused) | .name') ;;
    esac
    if [ "$dest" = folder ]; then
        mkdir -p "$dir" 2>/dev/null
        f=$(free "$dir/Screenshot_$(date +%Y-%m-%d_%H.%M.%S)") || { notify-send -u critical -a Screenshot "Screenshot not saved" "The folder $dir can't be written."; exit 1; }
    else
        # one file per shot, so an older notification never opens a newer picture; the last 5 stay
        f=$(free "${XDG_RUNTIME_DIR:-/tmp}/nexus-capture-$(date +%Y%m%d-%H%M%S)") || { notify-send -u critical -a Screenshot "Screenshot failed"; exit 1; }
        ls -1t "${f%/*}"/nexus-capture*.png 2>/dev/null | tail -n +6 | xargs -r -d '\n' rm -f
    fi
    if [ -n "$addr" ]; then grab_window "$addr" "$f"; else grim -o "$scr" "$f"; fi || { rm -f "$f"; notify-send -u critical -a Screenshot "Screenshot failed"; exit 1; }
    copied=1; wl-copy --type image/png < "$f" || copied=0
    if [ "$dest" = folder ]; then title="Screenshot saved"; body=${dir#"$HOME"/}; [ $copied = 0 ] || body+=" · also copied"
    elif [ $copied = 1 ]; then title="Screenshot copied"; body="In the clipboard"
    else rm -f "$f"; notify-send -u critical -a Screenshot "Screenshot failed" "The clipboard didn't take it."; exit 1; fi
    # the shell adds Open / Edit / Show in Files / Delete from the hint and runs them (services/Notifications.qml)
    notify-send -a Screenshot -i "$f" -h "string:image-path:$f" -h "string:x-nexus-file:$f" "$title" "$body"
    ;;
record)
    args=(--fullscreen); [ "${2:-0}" = 1 ] && args+=(--sound); [ -n "${3:-}" ] && args+=(--output "$3"); [ "${4:-0}" = 1 ] && args+=(--voice)
    exec bash "$(dirname "$0")/../../../scripts/videos/record.sh" "${args[@]}"
    ;;
esac
