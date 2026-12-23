#!/bin/sh
# One location fix from GeoClue: prints "<lat> <lon> <accuracy in metres>", or nothing.
# GeoClue answers nobody without an agent in the session, and Hyprland starts none: the package's own agent runs
# only while this lookup does (about 20 s), so nothing stays in memory. Used by services/Weather.qml.
export LC_ALL=C
d=/usr/lib/geoclue-2.0/demos
[ -x $d/agent ] || d=/usr/libexec/geoclue-2.0/demos
[ -x $d/agent ] && [ -x $d/where-am-i ] || exit 1
out=$(mktemp) || exit 1
agent=; look=
end() { [ -n "$look" ] && kill "$look" 2>/dev/null; [ -n "$agent" ] && kill "$agent" 2>/dev/null; rm -f "$out"; }
trap end EXIT
trap 'exit 1' INT TERM HUP
if ! pgrep -u "$(id -u)" -f "^$d/agent" >/dev/null; then $d/agent >/dev/null 2>&1 & agent=$!; sleep 1; fi
timeout 25 $d/where-am-i -t 18 -a 8 >"$out" 2>/dev/null & look=$!
wait "$look"; look=
# the most accurate of the fixes that came in
awk '{ v = $2; gsub(/[^0-9.-]/, "", v) }
    /^Latitude:/ { la = v } /^Longitude:/ { lo = v }
    /^Accuracy:/ { if (la != "" && (best == "" || v + 0 < best + 0)) { best = v; r = la " " lo " " v } }
    END { if (r != "") print r }' "$out"
