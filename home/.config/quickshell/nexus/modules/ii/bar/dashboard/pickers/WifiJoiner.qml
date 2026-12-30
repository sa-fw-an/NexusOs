import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// Joins a Wi-Fi network through wifi-join.sh. The password goes to nmcli's own prompt over stdin.
Item {
    id: root
    visible: false
    property var saved: []         // the networks that have a saved profile, by their own name: a profile can be called anything
    property string busySsid: ""
    property string failedSsid: "" // the last network that could not be joined, and why
    property string reason: ""     // password | gone | other
    signal joined(string ssid)
    signal failed(string ssid, string reason)

    function isSaved(ssid) { return root.saved.includes(ssid); }
    function clearError() { root.failedSsid = ""; root.reason = ""; }
    function join(ssid, password, hidden = false) {
        root.clearError();
        root.busySsid = ssid;
        const same = proc.running && proc.ssid === ssid && password === "";
        proc.next = same ? null : { ssid, password, hidden };
        proc.go();
    }
    Component.onCompleted: savedProc.running = true

    Process {
        id: proc
        property string ssid: ""
        property string secret: ""
        // One try at a time: a network chosen meanwhile waits for the running one to end (stopping nmcli halfway leaves
        // its profile behind). Only the last choice counts, and only its result is shown.
        property var next: null
        function go() {
            if (proc.running || !proc.next) return;
            const n = proc.next;
            proc.next = null;
            proc.ssid = n.ssid;
            proc.secret = n.password;
            proc.environment = { SSID: n.ssid, ASK: n.password !== "" ? "1" : "0", HIDDEN: n.hidden ? "1" : "0" };
            proc.stdinEnabled = true;
            proc.running = true;
        }
        command: ["bash", Quickshell.shellPath("modules/ii/bar/dashboard/pickers/wifi-join.sh")]
        stdout: StdioCollector { id: out }
        onStarted: {
            if (proc.secret !== "") proc.write(proc.secret + "\n");
            proc.secret = "";
            proc.stdinEnabled = false; // closes it: a second prompt ends the try instead of waiting
        }
        onExited: code => {
            if (proc.next) { Qt.callLater(proc.go); return; }
            const ssid = proc.ssid;
            root.busySsid = "";
            if (code === 0) root.joined(ssid);
            else {
                const word = out.text.trim();
                root.reason = word === "password" || word === "gone" ? word : "other";
                root.failedSsid = ssid;
                root.failed(ssid, root.reason);
            }
            savedProc.running = true;
            Network.update();
            Network.rescanWifi();
        }
    }
    Process {
        id: savedProc
        command: ["bash", "-c", `mapfile -t ids < <(nmcli -t -f UUID,TYPE connection show | sed -n 's/:802-11-wireless$//p')
[ \${#ids[@]} -eq 0 ] || nmcli -e no -g 802-11-wireless.ssid connection show "\${ids[@]}"`]
        environment: ({ LC_ALL: "C.UTF-8" })
        stdout: StdioCollector {
            onStreamFinished: root.saved = text.split("\n").filter(l => l !== "")
        }
    }
}
