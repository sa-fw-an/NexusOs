#!/usr/bin/env bash
# NexusOS capture toolbar backend (gap-capture). Called by CaptureBar.qml after the toolbar has closed.
#   capture.sh shot <screen|window|selection> <folder|clipboard> <delay s> <output name>
#   capture.sh record <screen|selection> <sound 0|1> <delay s>
#   capture.sh dry <same args as shot>   prints the plan only (IPC test, nothing captured)
#   kind "active" = the focused window at once (GNOME Alt+Print); CAPTURE_NOWAIT=1 skips the toolbar fade wait
#   (the Print keys call this too, so they save + copy + notify like GNOME instead of a silent clipboard copy)
# macOS Screenshot behaviour: pick first (window by clicking it, region by dragging), then the timer, then the grab;
# the file is saved to Pictures/Screenshots (or only the clipboard) and a notification with the image opens it.
# Window picking = slurp -r over the visible windows (`hyprctl clients`), the Hyprland-wiki grimblast approach.
# Recording reuses scripts/videos/record.sh (wf-recorder; running it again stops the recording).
set -u
op=$1; shift
[ "${CAPTURE_NOWAIT:-0}" = 1 ] || sleep 0.35 # let the toolbar fade out so it is not in the picture

windows() { # "x,y wxh label" for every mapped window on a visible desktop
    hyprctl clients -j | jq -r --argjson ws "$(hyprctl monitors -j | jq -c '[.[].activeWorkspace.id]')" \
        '.[] | select(.mapped and (.hidden | not) and (.workspace.id as $w | $ws | index($w) != null))
             | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1]) \(.class)"'
}

case "$op" in
shot|dry)
    kind=$1; dest=$2; delay=$3; scr=${4:-}
    [ -n "$scr" ] || scr=$(hyprctl monitors -j | jq -r '.[] | select(.focused) | .name')
    dir="$(xdg-user-dir PICTURES 2>/dev/null || echo "$HOME/Pictures")/Screenshots"
    if [ "$op" = dry ]; then echo "kind=$kind dest=$dest delay=$delay output=$scr dir=$dir windows=$(windows | wc -l)"; exit 0; fi
    geo=""
    case "$kind" in
        window) geo=$(windows | slurp -r) || exit 0 ;;
        selection) geo=$(slurp -d) || exit 0 ;;
        active) geo=$(hyprctl activewindow -j | jq -r 'if .address then "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])" else empty end')
                [ -n "$geo" ] || scr=$(hyprctl monitors -j | jq -r '.[] | select(.focused) | .name') ;; # no window: whole screen
    esac
    [ "$delay" -gt 0 ] 2>/dev/null && sleep "$delay"
    if [ "$dest" = folder ]; then
        mkdir -p "$dir"; f="$dir/Screenshot_$(date +%Y-%m-%d_%H.%M.%S).png"
    else
        f="${XDG_RUNTIME_DIR:-/tmp}/nexus-capture.png"
    fi
    if [ -n "$geo" ]; then grim -g "$geo" "$f"; else grim -o "$scr" "$f"; fi || { notify-send -a Screenshot "Screenshot failed"; exit 1; }
    wl-copy --type image/png < "$f"
    if [ "$dest" = folder ]; then title="Screenshot saved"; body="Pictures/Screenshots · also copied"; else title="Screenshot copied"; body="In the clipboard"; fi
    a=$(notify-send -a Screenshot -i "$f" -h "string:image-path:$f" -A open=Open "$title" "$body")
    [ "$a" = open ] && xdg-open "$f"
    ;;
record)
    kind=$1; sound=$2; delay=$3
    rec="$(dirname "$0")/../../../scripts/videos/record.sh"
    args=(); [ "$kind" = screen ] && args+=(--fullscreen); [ "$sound" = 1 ] && args+=(--sound)
    [ "$delay" -gt 0 ] 2>/dev/null && sleep "$delay"
    exec bash "$rec" "${args[@]}"
    ;;
esac
