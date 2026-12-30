pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common.act

// Commands that change something, for Runner.act(): a Process of the page is killed when the page is left, half way
// through installing a printer or behind a password question. `life.on` says whether the page is still there for the answer.
Singleton {
    id: root
    function run(cmd, cb, env, life) {
        const p = jobComp.createObject(root, { command: cmd, environment: env ?? {} });
        p.cb = cb ?? null;
        p.life = life;
        p.running = true;
    }
    Component {
        id: jobComp
        Process {
            id: job
            property var cb: null
            property var life: null
            property bool started: false // see Runner.qml
            stdout: StdioCollector { id: out }
            stderr: StdioCollector { id: err }
            function end(code, said, wrong) {
                if (job.life.on) { if (job.cb) job.cb(code, said, wrong); }
                else if (code !== 0 && code !== 126) // 126: the password was not given
                    Act.say(Translation.tr("That didn't work."), (wrong.trim() || said.trim()).split("\n").pop() || `${job.command[0]} (${code})`);
                job.destroy();
            }
            onStarted: job.started = true
            onRunningChanged: if (!running && !job.started) job.end(127, "", `${job.command?.[0] ?? ""}: command not found`)
            onExited: code => job.end(code, out.text, err.text)
        }
    }
}
