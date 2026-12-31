pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// Who uses this computer, asked from the system
Singleton {
    id: root
    readonly property string user: SystemInfo.username
    readonly property string realName: SystemInfo.realName
    readonly property string firstName: (root.realName || root.user).split(" ")[0]
    readonly property string host: hostFile.text().trim()
    readonly property string picture: SystemInfo.picture
    readonly property string initial: (Array.from(root.firstName || "?")[0] ?? "?").toUpperCase()

    FileView { id: hostFile; path: "/etc/hostname"; blockLoading: true; watchChanges: true; onFileChanged: reload(); printErrors: false }
}
