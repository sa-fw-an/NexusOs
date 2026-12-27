pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// Who uses this computer, asked from the system
Singleton {
    id: root
    readonly property string user: SystemInfo.username
    property string realName: ""
    readonly property string firstName: (root.realName || root.user).split(" ")[0]
    readonly property string host: hostFile.text().trim()
    property string picture: "" // file url, "" without one
    readonly property string initial: (Array.from(root.firstName || "?")[0] ?? "?").toUpperCase()

    FileView { id: hostFile; path: "/etc/hostname"; blockLoading: true; printErrors: false }
    Process {
        running: true
        command: ["sh", "-c", 'getent passwd "$(id -un)" | cut -d: -f5 | cut -d, -f1; for f in "$HOME/.face" "$HOME/.face.icon" "/var/lib/AccountsService/icons/$(id -un)"; do [ -s "$f" ] && { printf "%s\\n" "$f"; break; }; done']
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.split("\n");
                root.realName = l[0]?.trim() ?? "";
                root.picture = l[1] ? "file://" + l[1].split("/").map(encodeURIComponent).join("/") : "";
            }
        }
    }
}
