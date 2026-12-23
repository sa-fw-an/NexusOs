#!/usr/bin/env bash
# run.sh [folder with LockContext.qml and logic/]: lock tests with a fake sensor and password check.
# Touches no lock, no PAM and no screen.
here="$(cd "$(dirname "$0")" && pwd)"; src="${1:-$HOME/.config/quickshell/nexus/modules/common/panels/lock}"
t="$(mktemp -d)"; trap 'rm -rf "$t"' EXIT
# *.cases.qml: they need the fakes below, so qmltestrunner must not find them by itself (it runs tst_*.qml)
cp "$here/lock.cases.qml" "$t/tst_lock.qml"; cp "$src/LockContext.qml" "$t/"; [ -d "$src/logic" ] && cp -r "$src/logic" "$t/"
# LockScreen without the windows it draws: the fakes have no layer shell
python3 -I - "$src/LockScreen.qml" "$t/LockScreen.qml" <<'PY'
import re, sys
s = open(sys.argv[1]).read()
def drop(s, start):            # a block, by its braces
    a = s.index(start); i = s.index("{", a); n = 0
    while True:
        n += {"{": 1, "}": -1}.get(s[i], 0); i += 1
        if n == 0: return s[:a] + s[i:]
s = drop(s, "    Variants {"); s = drop(s, "    LazyLoader {")
open(sys.argv[2], "w").write(s)
PY
[ -d "$src/logic" ] && cp "$here/lockscreen.cases.qml" "$t/tst_lockscreen.qml"
r=0; [ -d "$src/logic" ] && { node "$here/lock.test.mjs" "$src/logic/lockLogic.js" || r=1; }
env -u WAYLAND_DISPLAY -u DISPLAY LC_ALL=C.UTF-8 HOME="$t" XDG_RUNTIME_DIR="$t" XDG_CACHE_HOME="$t" DBUS_SESSION_BUS_ADDRESS=/dev/null QT_QPA_PLATFORM=offscreen \
    timeout 120 nice -n 10 /usr/lib/qt6/bin/qmltestrunner -input "$t" -import "$here/stubs" 2>&1 | grep -vE '^(PASS|Config|Info|\*|QINFO|QDEBUG)' || true
exit "$((r | PIPESTATUS[0]))"
