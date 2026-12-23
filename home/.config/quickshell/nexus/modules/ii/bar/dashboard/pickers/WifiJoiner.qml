import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// Joins a Wi-Fi network through wifi-join.sh. The password goes to nmcli's own prompt over stdin.
Item {
    id: root
    visible: false
    property var saved: []         // names of the saved Wi-Fi profiles
    property string busySsid: ""
    property string failedSsid: "" // the last network that could not be joined, and why
    property string reason: ""     // password | gone | other
    signal joined(string ssid)
    signal failed(string ssid, string reason)

    function isSaved(ssid) { return root.saved.includes(ssid); }
    function clearError() { root.failedSsid = ""; root.reason = ""; }
    function join(ssid, password, hidden = false) {
        if (root.busySsid !== "") return;
        root.clearError();
        root.busySsid = ssid;
        proc.secret = password;
        proc.environment = { SSID: ssid, ASK: password !== "" ? "1" : "0", HIDDEN: hidden ? "1" : "0" };
        proc.stdinEnabled = true;
        proc.running = true;
    }
    Component.onCompleted: savedProc.running = true

    Process {
        id: proc
        property string secret: ""
        command: ["bash", Quickshell.shellPath("modules/ii/bar/dashboard/pickers/wifi-join.sh")]
        stdout: StdioCollector { id: out }
        onStarted: {
            if (proc.secret !== "") proc.write(proc.secret + "\n");
            proc.secret = "";
            proc.stdinEnabled = false; // closes it: a second prompt ends the try instead of waiting
        }
        onExited: code => {
            const ssid = root.busySsid;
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
        command: ["nmcli", "-t", "-e", "no", "-f", "TYPE,NAME", "connection", "show"]
        environment: ({ LC_ALL: "C.UTF-8" })
        stdout: StdioCollector {
            onStreamFinished: root.saved = text.split("\n").filter(l => l.startsWith("802-11-wireless:")).map(l => l.slice(16))
        }
    }
}
