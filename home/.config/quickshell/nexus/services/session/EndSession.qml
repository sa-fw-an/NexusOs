pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// Log out, restart and shut down: scripts/session/leave.sh asks the programs to close and names the ones that still
// have something to save; modules/ii/sessionScreen/LeavingCard.qml shows them. Nothing runs unless somebody is leaving.
Singleton {
    id: root
    property string action: ""      // logout | restart | shutdown | firmware, "" = nobody is leaving
    property var blockers: []       // [{ address, name }] programs that are still open
    property bool installing: false // programs are being installed or updated
    property bool unknown: false    // nobody can say which programs are open
    readonly property bool waiting: root.action !== "" && (root.blockers.length > 0 || root.installing || root.unknown)
    property var pending: []
    property string instead: ""     // another way to leave was chosen meanwhile
    property string next: ""        // "without saving" was pressed: what to do once the waiting script is gone

    function start(id: string): void {
        if (proc.running) {
            if (id === root.action || root.next !== "") return;
            root.instead = id;
            proc.running = false;
            return;
        }
        root.action = id;
        proc.exec([Quickshell.shellPath("scripts/session/leave.sh"), id]);
    }
    function anyway(): void {
        if (!root.waiting) return;
        root.next = root.action;
        proc.running = false;
    }
    function cancel(): void {
        root.instead = root.next = "";
        proc.running = false;
        root.reset();
    }
    function reset(): void {
        root.action = "";
        root.blockers = [];
        root.installing = false;
        root.unknown = false;
        root.pending = [];
    }
    function appName(cls: string, title: string): string {
        const e = DesktopEntries.byId(cls) ?? DesktopEntries.heuristicLookup(cls);
        return e?.name || cls || title;
    }

    Process {
        id: proc
        stdout: SplitParser {
            onRead: line => {
                const p = line.split("\t");
                if (p[0] === "wait") root.pending.push({ address: p[1], name: root.appName(p[2] ?? "", p[3] ?? "") });
                else if (p[0] === "busy" || p[0] === "unknown") root.pending.push({ address: "", name: p[0] });
                else if (p[0] === ".") {
                    const seen = {};
                    root.installing = root.pending.some(x => x.address === "" && x.name === "busy");
                    root.unknown = root.pending.some(x => x.address === "" && x.name === "unknown");
                    root.blockers = root.pending.filter(x => x.address !== "" && !seen[x.name] && (seen[x.name] = true));
                    root.pending = [];
                } else if (p[0] === "go") { root.blockers = []; root.installing = false; root.unknown = false; }
            }
        }
        onExited: {
            const id = root.next, instead = root.instead;
            root.next = root.instead = "";
            root.reset();
            if (id === "" && instead !== "") Qt.callLater(root.start, instead);
            if (id !== "") Quickshell.execDetached([Quickshell.shellPath("scripts/session/leave.sh"), id, "now"]);
        }
    }
}
