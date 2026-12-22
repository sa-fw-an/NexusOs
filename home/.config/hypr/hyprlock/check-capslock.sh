#!/usr/bin/env bash
# hyprlock fallback lock: Caps Lock warning (from end-4/dots-hyprland hyprlock/check-capslock.sh; NexusOS wording)
MAIN_KB_CAPS=$(hyprctl devices | grep -B 6 "main: yes" | grep "capsLock" | head -1 | awk '{print $2}')
if [ "$MAIN_KB_CAPS" = "yes" ]; then echo "Caps Lock is on"; else echo ""; fi
