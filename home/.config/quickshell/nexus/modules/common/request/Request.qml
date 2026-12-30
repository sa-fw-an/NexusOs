import QtQuick
import Quickshell.Io

/**
 * A command whose whole output is one answer: `ask([command])`, then `onAnswered: (text, code) => ...`.
 * Asking again or `cancel()` drops the earlier run. A plain Process that is stopped and started again first
 * delivers the cut-off output of the stopped run, when the caller's properties already belong to the new question.
 * A program that isn't installed answers with an empty text and code 127 (a plain Process stays silent).
 */
Process {
    id: root

    property bool busy: false // an answer is on its way
    property bool _stale: false
    property bool _exited: false
    property Timer _force: Timer { // it ignores SIGTERM
        interval: 3000
        onTriggered: root.signal(9)
    }

    signal answered(string text, int code)

    function ask(cmd) {
        root.cancel();
        if (cmd) root.command = cmd;
        root.busy = true;
        root.running = true; // waits for the stopped run to end
    }
    function cancel() {
        root.busy = false;
        if (!root.running) return;
        root._stale = true;
        root.running = false;
        if (!root._force.running) root._force.start();
    }

    stdout: StdioCollector { id: out }
    onExited: code => {
        root._force.stop();
        root._exited = true;
        if (root._stale) { root._stale = false; return; }
        root.busy = false;
        root.answered(out.text, code);
    }
    onRunningChanged: {
        if (root.running) { root._exited = false; return; } // asked again from onAnswered: that end has been dealt with
        if (root._exited) { root._exited = false; return; }
        root._force.stop(); // it could not be started
        const again = root._stale && root.busy;
        root._stale = false;
        if (again) { root.running = true; return; }
        if (!root.busy) return;
        root.busy = false;
        root.answered("", 127);
    }
}
