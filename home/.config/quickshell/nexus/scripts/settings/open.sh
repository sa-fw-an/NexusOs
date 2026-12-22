#!/usr/bin/env bash
# Open NexusOS Settings, optionally on a page: open.sh sound | wifi | bluetooth | displays | ...
#   open.sh --toggle   close it if it is the focused window, otherwise open/focus it (SUPER+I)
# Settings lives inside the nexus shell (modules/settings/SettingsWindow.qml), so this is just an IPC call.
# Falls back to the standalone `qs -p settings.qml` app when the nexus shell isn't running.
page="${1:-}"
action=open
[ "$page" = "--toggle" ] && { action=toggle; page=""; }
if [ "$action" = toggle ]; then
    qs -c nexus ipc call settings toggle >/dev/null 2>&1 && exit 0
else
    qs -c nexus ipc call settings open "$page" >/dev/null 2>&1 && exit 0
fi

# Fallback: standalone process
qml="$HOME/.config/quickshell/nexus/settings.qml"
pid=""
for p in $(pgrep -x qs); do
    if tr '\0' ' ' < "/proc/$p/cmdline" 2>/dev/null | grep -q "settings.qml"; then pid=$p; break; fi
done
if [ -n "$pid" ]; then
    [ -n "$page" ] && qs -p "$qml" ipc call settings page "$page" >/dev/null 2>&1
    hyprctl eval "hl.dispatch(hl.dsp.focus({ window = \"pid:$pid\" }))" >/dev/null 2>&1
else
    NEXUS_SETTINGS_PAGE="$page" exec qs -p "$qml"
fi
