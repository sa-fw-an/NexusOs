#!/bin/bash
# Run nexus-rdpd in the foreground against the live Hyprland session (dev/testing only;
# no autostart yet). Stops by itself after MINUTES (default 30). Ctrl-C removes RDP-1.
# Usage: tools/run-dev.sh [minutes] [nexus-rdpd options...]
MIN=${1:-30}; shift || true
cd "$(dirname "$0")/.."
export XDG_RUNTIME_DIR=/run/user/$(id -u)
export WAYLAND_DISPLAY=${WAYLAND_DISPLAY:-wayland-1}
export HYPRLAND_INSTANCE_SIGNATURE=${HYPRLAND_INSTANCE_SIGNATURE:-$(ls -t $XDG_RUNTIME_DIR/hypr | head -1)}
exec timeout --foreground "${MIN}m" ./build/nexus-rdpd "$@"
