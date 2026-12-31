#!/usr/bin/env bash
# "Display connected" notification (from custom/displays.lua) with a button
# that opens Settings → Displays.  $1 = display name, $2 = resolution, $3 = what it does
what=${3:-"It is on."}
act=$(timeout 600 notify-send -a "Displays" -i video-display -A "open=Display settings" \
    "Display connected: $1${2:+ $2}" "$what Arrange it in Display settings.")
[ "$act" = "open" ] && qs -c nexus ipc call settings open Displays >/dev/null 2>&1
exit 0
