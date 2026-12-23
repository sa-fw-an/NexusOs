#!/bin/sh
# NexusOS perf: at login, wait until the login burst has settled (>= 14 s and CPU < 40 %; no wait later).
"$HOME/.local/bin/nexus-late-start" 14 true
# Only one starter at a time (login runs mission/start.sh and snap/start.sh together). The lock fd is kept by
# the qs daemon, so later starts while it runs exit at once.
exec 8>"${XDG_RUNTIME_DIR:-/tmp}/nexus-mission-start.lock"
flock -n 8 || exit 0
# Start Mission Control once. Both desktop profiles call this on (live) startup, so it must be
# idempotent: do nothing if a `qs -c mission` daemon is already running. Client invocations
# (`qs -c mission ipc ...`, `qs -c mission log`) are not the daemon and must not count.
for p in $(pgrep -x qs); do
    args=$(tr "\0" " " < "/proc/$p/cmdline" 2>/dev/null)
    case "$args" in
        *"-c mission ipc "*|*"-c mission log"*|*"-c mission kill"*|*"-c mission list"*) ;;
        *"-c mission "*) exit 0 ;;
    esac
done
# NexusOS: the per-request Hyprland socket close (normal end of reply) logged a warning every time; the
# QT_LOGGING_RULES pragma in shell.qml is applied too late to silence it.
exec nice -n 4 ionice -c 2 -n 7 -- "$HOME/.local/bin/nexus-qs-env" qs -c mission --log-rules "quickshell.io.socket.warning=false"
