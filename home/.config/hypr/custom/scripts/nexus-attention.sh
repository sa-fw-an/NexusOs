#!/bin/bash
# NexusOS (custom/wm.lua): attention for windows that ask for it, GNOME style.
#   nexus-attention.sh <address> <class>   "“App” is ready" notification; Show brings the window to you
#   nexus-attention.sh --bell              system bell sound (sound theme), if event sounds are on
if [ "$1" = "--bell" ]; then
    [ "$(gsettings get org.gnome.desktop.sound event-sounds 2>/dev/null)" = "false" ] && exit 0
    theme=$(gsettings get org.gnome.desktop.sound theme-name 2>/dev/null | tr -d "'")
    for f in "/usr/share/sounds/${theme:-freedesktop}/stereo/bell.oga" /usr/share/sounds/freedesktop/stereo/bell.oga; do
        [ -f "$f" ] && exec pw-play --volume 0.6 "$f"
    done
    exit 0
fi
addr=$1 class=$2
[ -n "$addr" ] || exit 1
# app name from its .desktop file (StartupWMClass or file name), else the class
name=""
for d in "$HOME/.local/share/applications" /usr/share/applications /var/lib/flatpak/exports/share/applications; do
    [ -d "$d" ] || continue
    f=$(grep -l -i -x -F "StartupWMClass=$class" "$d"/*.desktop 2>/dev/null | head -1) # -F: a class is not a regex
    [ -z "$f" ] && [ -f "$d/$class.desktop" ] && f="$d/$class.desktop"
    if [ -n "$f" ]; then name=$(grep -m1 '^Name=' "$f" | cut -d= -f2-); icon=$(grep -m1 '^Icon=' "$f" | cut -d= -f2-); break; fi
done
[ -n "$name" ] || { name=${class##*.}; name=${name^}; }
[ -n "$name" ] || name="A window"
act=$(notify-send -a "$name" -i "${icon:-dialog-information}" -t 8000 -h int:transient:1 \
    -h "string:x-canonical-private-synchronous:nexus-attention-$addr" \
    -A "show=Show" "“$name” is ready" 2>/dev/null)
[ "$act" = "show" ] || exit 0
# Show: a minimized window comes back onto the desktop you're on, then it gets focus (follows to its desktop)
ws=$(hyprctl clients -j | jq -r --arg a "$addr" '.[]|select(.address==$a)|.workspace.name')
[ -n "$ws" ] || exit 0
if [ "$ws" = "special:minimized" ]; then
    cur=$(hyprctl activeworkspace -j | jq -r .id)
    hyprctl dispatch "hl.dsp.window.move({ workspace = $cur, follow = false, window = \"address:$addr\" })" >/dev/null
fi
hyprctl dispatch "hl.dsp.focus({ window = \"address:$addr\" })" >/dev/null
