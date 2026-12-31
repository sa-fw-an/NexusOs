#!/bin/bash
# key.sh play-pause|next|previous: a media key, for the player the bar shows. Only this script acts, once per press: the
# shell just keeps the player's name in a file (services/MprisController.qml), so it does not matter how slow it is.
case $1 in play-pause|next|previous) ;; *) echo "usage: key.sh play-pause|next|previous" >&2; exit 2 ;; esac
bus=org.mpris.MediaPlayer2
read -r p 2>/dev/null < "${XDG_RUNTIME_DIR:-/tmp}/nexus-player"
playerctl -l 2>/dev/null | grep -qxF -- "$p" || p="" # closed since, or nothing noted
[ -n "$p" ] || p=$(playerctl -l 2>/dev/null | head -n 1)
[ -n "$p" ] || exit 0
# nothing after this track: go to its end
if [ "$1" = next ] && [ "$(busctl --user --timeout=1 get-property "$bus.$p" /org/mpris/MediaPlayer2 "$bus.Player" CanGoNext 2>/dev/null)" = "b false" ]; then
    us=$(playerctl -p "$p" metadata mpris:length 2>/dev/null)
    [[ $us =~ ^[0-9]{1,15}$ ]] && exec playerctl -p "$p" position "$((us / 1000000))"
    exit 0
fi
exec playerctl -p "$p" "$1"
