import QtQuick
import Quickshell.Io

// Runs commands asynchronously: runner.run(["cmd", "arg"], (exitCode, stdout, stderr) => {})
// act() is for what changes something: it goes on when the page is left, and a failure is told then
Item {
    id: root
    visible: false
    readonly property var life: ({ on: true })
    Component.onDestruction: root.life.on = false
    function act(cmd, cb, env) { Jobs.run(cmd, cb, env, root.life); }
    function run(cmd, cb, env) {
        const p = procComp.createObject(root, { command: cmd, environment: env ?? {} });
        p.cb = cb ?? null;
        p.running = true;
    }
    Component {
        id: procComp
        Process {
            id: proc
            property var cb: null
            // a binary that isn't installed never starts, so Quickshell emits no exited(): the callback
            // never ran (spinners and "busy" rows stuck) and the Process leaked. Report it as the shell's 127.
            property bool started: false
            stdout: StdioCollector { id: out }
            stderr: StdioCollector { id: err }
            onStarted: proc.started = true
            onRunningChanged: if (!running && !proc.started) {
                if (proc.cb) proc.cb(127, "", `${proc.command?.[0] ?? ""}: command not found`);
                proc.destroy();
            }
            onExited: code => {
                if (proc.cb) proc.cb(code, out.text, err.text);
                proc.destroy();
            }
        }
    }
}
