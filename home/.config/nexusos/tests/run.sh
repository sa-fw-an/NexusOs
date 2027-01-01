#!/bin/bash
# run.sh [quickshell folder] : every test here at once, one line each. ALL=1 adds the guard of the lock screen (nexus-lock), which takes minutes: it waits as long as the real one.
# Needs node, python3, lua and Qt's qmltestrunner. Touches no screen, no lock and no setting.
here=$(cd "$(dirname "$0")" && pwd); Q=$(realpath "${1:-$here/../../quickshell}"); L=$(mktemp -d); trap 'rm -rf "$L"' EXIT
hypr=$(dirname "$Q")/hypr/custom; [ -d "$hypr" ] || hypr=$(realpath "$here/../../hypr/custom") # beside the shells under test
runner=/usr/lib/qt6/bin/qmltestrunner; lock=$Q/nexus/modules/common/panels/lock
one() { # name command...
    local n=$1 s=$SECONDS rc; shift; nice -n 10 "$@" > "$L/$n.out" 2>&1; rc=$?
    { [ $rc = 0 ] && echo "ok    $n ($((SECONDS - s)) s)$(grep -o ' ([^()]*left out)' "$L/$n.out" | tail -1)"; } || { echo "FAIL  $n"; tail -n 15 "$L/$n.out" | sed 's/^/        /'; echo "$n" >> "$L/bad"; }
}
cd "$here" || exit 1
for f in *.test.mjs; do one "${f%.test.mjs}" node "$f" "$Q" & done; wait
one calendar python3 calendar.test.py "$Q" &
one appimage python3 appimage.test.py "$Q" &
bin=$(dirname "$Q")/../.local/bin/nexus-app-bars; [ -f "$bin" ] || bin=$here/../../../.local/bin/nexus-app-bars
one updates python3 updates.test.py "$(dirname "$bin")/../.." &
one app-bars python3 app-bars.test.py "$bin" &
one app-bars-windows lua app-bars.test.lua "$hypr" &
one lock bash lock/run.sh "$lock" &
one minimize lua minimize.test.lua "$hypr" &
one together lua together.test.lua "$hypr" &
one tiling lua tiling.test.lua "$hypr/tiling.lua" &
one config lua config.test.lua "$hypr/.." &
one dark-close lua dark-close.test.lua "$hypr/darkclose.lua" &
for f in tst_*.qml; do one "${f%.qml}" env -u WAYLAND_DISPLAY -u DISPLAY QT_QPA_PLATFORM=offscreen "$runner" -input "$f" & done; wait
[ -z "${ALL:-}" ] || one guard bash lock/guard.sh
[ ! -s "$L/bad" ] && echo "all fine" || { echo "failed: $(tr '\n' ' ' < "$L/bad")"; exit 1; }
