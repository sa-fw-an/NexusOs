#!/bin/bash
# Run INSIDE a container where NexusOS is installed (KEEP=1 tests/run-containers.sh), as that user; needs xvfb.
# Hyprland checks its config (no compositor is started); every shell config must load and stay up for some seconds
# on a virtual X server. That says nothing about a real screen, GPU or Wayland-only parts.
set -u; bad=0; export PATH="$HOME/.local/bin:$PATH"
W=$(mktemp -d); export XDG_RUNTIME_DIR="$W/rt"; mkdir -m 700 "$W/rt"
# Hyprland's check mode crashes on any hl.timer call (it has no event loop), so the check uses a copy without timers
{ echo 'hl.timer = function() return { set_enabled = function() end } end'; cat ~/.config/hypr/hyprland.lua; } > ~/.config/hypr/check-tmp.lua
timeout 40 Hyprland --verify-config -c ~/.config/hypr/check-tmp.lua > "$W/v" 2>&1; rc=$?; rm -f ~/.config/hypr/check-tmp.lua
echo "Hyprland config: exit $rc, $(tail -1 "$W/v" | cut -c1-150)"; [ $rc = 0 ] || { bad=1; sed -n '/Config parsing result/,$p' "$W/v" | head -20; }
export QT_QPA_PLATFORM=xcb DISPLAY=:7 QT_QUICK_BACKEND=software; Xvfb :7 -screen 0 1280x800x24 >/dev/null 2>&1 & X=$!; sleep 1
for c in nexus spotlight mission; do
    timeout 9 qs -c $c > "$W/$c" 2>&1; rc=$?
    if [ $rc = 124 ] && grep -q 'Configuration Loaded' "$W/$c"; then echo "$c: loaded, ran until stopped"; else echo "$c: FAIL (exit $rc)"; tail -5 "$W/$c"; bad=1; fi
done
# open every Settings page once: each must put a new page object on the screen
export LC_ALL=C.UTF-8
settings() { timeout 20 qs -c nexus ipc call settings "$@" 2>/dev/null < /dev/null | tail -1; }
timeout 400 qs -c nexus > "$W/s" 2>&1 & S=$!; sleep 9; n=0 old=""
while read -r p; do
    a=$(settings page "$p"); new=""
    for _ in $(seq 20); do
        new=$(settings pageCall toString ""); case "$new" in *"(0x"*) [ "$new" = "$old" ] || break ;; esac
        new=""; sleep 0.4
    done
    if [ "$a" = ok ] && [ -n "$new" ]; then n=$((n + 1)); old=$new; else echo "settings: FAIL, page $p does not open (${a:-no answer})"; bad=1; fi
done < <(sed -nE 's/^ *\{ name: "([^"]+)", icon.*/\1/p' ~/.config/quickshell/nexus/modules/settings/SettingsPages.qml)
kill $S 2>/dev/null; wait $S 2>/dev/null
grep -E 'is not a type|is not installed|unavailable|Expected token|Cannot assign to non-existent' "$W/s" | sort -u | head > "$W/e"
[ $n -gt 0 ] || { bad=1; tail -15 "$W/s"; }
if [ -s "$W/e" ]; then echo "settings: FAIL"; cat "$W/e"; bad=1; else echo "settings: $n pages opened"; fi
kill $X; rm -rf "$W"; exit $bad
