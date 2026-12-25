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
printf 'import QtQuick\nItem { property size targetSize }\n' > "$t/LockBackdrop.qml"
# the key handling of the real password surface (LockSurface.qml), cut out of it, around a plain field
surface="$src/../../../ii/lock/LockSurface.qml"
[ -e "$surface" ] && grep -q 'id: nextInput' "$surface" && { python3 -I - "$surface" "$t/KeyField.qml" <<'PY'
import re, sys
s = open(sys.argv[1]).read()
def block(start, back=0):      # from `start` to the end of its braces
    a = s.index(start); i = s.index("{", a); n = 0
    while True:
        n += {"{": 1, "}": -1}.get(s[i], 0); i += 1
        if n == 0: return s[a:i]
nx = s[s.rindex("    TextInput {", 0, s.index("id: nextInput")):]; keep = s; s = nx; nx = block("    TextInput {"); s = keep
open(sys.argv[2], "w").write("""import QtQuick
import QtQuick.Controls
import qs
MouseArea {
    id: root
    required property LockContext context
    property bool preview: false; property bool powerMenuOpen: false; property bool ctrlHeld: false; property bool releasing: false
    readonly property bool busy: !root.preview && root.context.unlockInProgress
    signal previewCloseRequested()
    function wake() {}
    FocusScope { id: powerMenu }
    Item { id: powerButton }
    property alias box: passwordBox
""" + block("    function forceFieldFocus()") + "\n" + block("    Keys.onPressed: event =>") + "\n" + block("    Keys.onReleased: event =>") + "\n" + nx + """
    FocusScope { width: 200; height: 40
        TextField {
            id: passwordBox
            enabled: !root.busy
            echoMode: TextInput.Password
            onTextChanged: root.context.currentText = text
            onAccepted: root.context.tryUnlock(root.ctrlHeld)
            Connections { target: root.context; function onCurrentTextChanged() { passwordBox.text = root.context.currentText; } }
        }
    }
    Component.onCompleted: forceFieldFocus()
}
""")
PY
cp "$here/keys.cases.qml" "$t/tst_keys.qml"; }
# the stand-in lock screen, whole; only its "end this program" is taken out
standin="$src/../../../../../lock-standin/shell.qml"
[ -e "$standin" ] && { sed 's/Qt\.quit()/void 0/g' "$standin" > "$t/Standin.qml"; cp "$here/standin.cases.qml" "$t/tst_standin.qml"; }
r=0; [ -d "$src/logic" ] && { node "$here/lock.test.mjs" "$src/logic/lockLogic.js" || r=1; }
env -u WAYLAND_DISPLAY -u DISPLAY LC_ALL=C.UTF-8 HOME="$t" XDG_RUNTIME_DIR="$t" XDG_CACHE_HOME="$t" DBUS_SESSION_BUS_ADDRESS=/dev/null QT_QPA_PLATFORM=offscreen \
    timeout 120 nice -n 10 /usr/lib/qt6/bin/qmltestrunner -input "$t" -import "$here/stubs" 2>&1 | grep -vE '^(PASS|Config|Info|\*|QINFO|QDEBUG)' || true
exit "$((r | PIPESTATUS[0]))"
