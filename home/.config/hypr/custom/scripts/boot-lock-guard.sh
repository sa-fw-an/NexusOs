#!/bin/bash
# NexusOS boot lock guard. The session autologins and the NexusOS shell locks
# itself at startup (lock.launchOnStartup). Meanwhile the session splash
# (qs -c nexus-splash, drawn above the lock) continues the boot animation.
# Once the lock is up and has had a moment to draw, the splash is told to fade
# out. If the lock has not engaged within ~20 s, fall back to hyprlock so the
# desktop is never left open.
cfg="$HOME/.config/nexusos/config.json"
end_splash() {
    qs -c nexus-splash ipc call splash finish >/dev/null 2>&1
    sleep 0.6
    pkill -x -u "$USER" swaybg   # static first-frame copy of the splash (custom/env.lua)
}
# NexusOS perf: jq instead of a python3 start-up during the login burst; poll every 0.5 s (was 0.25 s:
# each poll starts a qs IPC client)
if [ "$(jq -r '.lock.launchOnStartup' "$cfg" 2>/dev/null)" != true ]; then
    sleep 2; end_splash; exit 0
fi
for _ in $(seq 1 40); do
    if [ "$(qs -c nexus ipc call lock wasLocked 2>/dev/null)" = "true" ]; then
        sleep 2.2      # let the lock, its blurred background and clock load and draw underneath
        end_splash
        exit 0
    fi
    sleep 0.5
done
end_splash
pidof hyprlock >/dev/null || exec hyprlock
