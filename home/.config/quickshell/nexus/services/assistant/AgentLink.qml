import QtQuick
import Quickshell
import Quickshell.Io

/**
 * One running agent, spoken to in the Agent Client Protocol (JSON-RPC, one message per line, over its
 * stdin and stdout; https://agentclientprotocol.com). No port is opened.
 */
Scope {
    id: root
    property var command: []
    property string workDir: ""
    readonly property bool running: proc.running
    property bool ready: false // it has answered "initialize"
    property bool closing: false
    property bool refused: false // it answered "initialize" with an error: starting it again gives the same
    property string errorTail: ""
    property int nextId: 1
    property var waiting: ({}) // request id -> callback(error, result)

    signal connected()
    signal update(string session, var data)
    signal permission(var requestId, var params)
    signal closed(bool expected, string detail)

    function start() {
        if (proc.running) return;
        root.closing = root.refused = false;
        root.errorTail = "";
        proc.stdinEnabled = true;
        proc.running = true;
    }
    // Closing its input ends an agent cleanly, also one that runs as another user and ignores our signals.
    function stop() {
        if (!proc.running) return;
        root.closing = true;
        root.ready = false;
        proc.stdinEnabled = false;
        killTimer.restart();
    }
    function send(message) { proc.write(JSON.stringify(Object.assign({ jsonrpc: "2.0" }, message)) + "\n"); }
    function request(method, params, callback) {
        const id = root.nextId++;
        root.waiting[id] = callback;
        root.send({ id: id, method: method, params: params });
    }
    function notify(method, params) { root.send({ method: method, params: params }); }
    function answerPermission(requestId, optionId) {
        root.send({ id: requestId, result: { outcome: optionId ? { outcome: "selected", optionId: optionId } : { outcome: "cancelled" } } });
    }

    function receive(line) {
        let m;
        try { m = JSON.parse(line); } catch (e) { return; } // not a protocol line
        if (!m || typeof m !== "object") return;
        if (m.method === undefined) {
            const callback = root.waiting[m.id];
            delete root.waiting[m.id];
            if (callback) callback(m.error ?? null, m.result ?? {});
        } else if (m.method === "session/update") {
            if (m.params?.update) root.update(m.params.sessionId ?? "", m.params.update);
        } else if (m.method === "session/request_permission") {
            root.permission(m.id, m.params ?? {});
        } else if (m.id !== undefined) {
            root.send({ id: m.id, error: { code: -32601, message: "Method not found" } }); // no file or terminal access is offered
        }
    }

    Timer {
        id: killTimer
        property bool asked: false // it was told to end and did not
        interval: asked ? 3000 : 10000
        onTriggered: {
            if (asked) { proc.signal(9); return; }
            asked = true;
            proc.running = false;
            if (proc.running) restart();
        }
    }

    Process {
        id: proc
        command: root.command
        workingDirectory: root.workDir
        stdout: SplitParser { onRead: line => root.receive(line) }
        stderr: SplitParser { onRead: line => root.errorTail = (root.errorTail + "\n" + line).slice(-1500) }
        onStarted: root.request("initialize", {
            protocolVersion: 1,
            clientInfo: { name: "nexusos", title: "NexusOS", version: "1" },
            clientCapabilities: { fs: { readTextFile: false, writeTextFile: false }, terminal: false }
        }, (error, result) => {
            if (error) { root.errorTail = error.message ?? ""; root.refused = true; root.stop(); return; }
            root.ready = true;
            root.connected();
        })
        onRunningChanged: { // also covers a program that could not be started at all
            if (proc.running) return;
            killTimer.stop();
            killTimer.asked = false;
            root.ready = false;
            root.waiting = ({});
            root.closed(root.closing && !root.refused, root.errorTail.trim());
            root.closing = false;
        }
    }
}
