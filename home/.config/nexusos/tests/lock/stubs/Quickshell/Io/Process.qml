import QtQuick
QtObject {
    property var command: []
    property bool running: false
    property QtObject stdout
    property QtObject stderr
    signal exited(int exitCode, int exitStatus)
    property var execs: []
    function exec(o) { execs = execs.concat([o]); }
    function finish(code, out) { stdout.text = out; running = false; exited(code, 0); }
}
