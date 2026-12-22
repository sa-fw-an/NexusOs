#!/usr/bin/env bash
# hyprlock fallback lock: battery line (from end-4/dots-hyprland hyprlock/status.sh; NexusOS wording)
for battery in /sys/class/power_supply/*BAT*; do
  [ -f "$battery/uevent" ] || continue
  cap=$(cat "$battery/capacity" 2>/dev/null)
  case "$(cat "$battery/status" 2>/dev/null)" in
    Charging) echo "Charging · ${cap}%" ;;
    Full|"Not charging") echo "Plugged in · ${cap}%" ;;
    *) echo "${cap}% battery" ;;
  esac
  exit 0
done
echo ""
