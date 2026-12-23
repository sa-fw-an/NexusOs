pragma Singleton

import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    property bool packageManagerRunning: false
    property bool downloadRunning: false
    property bool sleepOff: false // server mode: systemd's sleep targets are masked
    Process {
        running: true
        command: ["systemctl", "show", "-p", "LoadState", "--value", "sleep.target"]
        stdout: StdioCollector { onStreamFinished: root.sleepOff = text.trim() === "masked" }
    }

    function refresh() {
        packageManagerRunning = false;
        downloadRunning = false;
        detectPackageManagerProc.running = false;
        detectPackageManagerProc.running = true;
        detectDownloadProc.running = false;
        detectDownloadProc.running = true;
    }

    Process {
        id: detectPackageManagerProc
        command: ["bash", "-c", "\"$HOME/.local/bin/nexus-pkg\" is-busy"]
        onExited: (exitCode, exitStatus) => {
            root.packageManagerRunning = (exitCode === 0);
        }
    }

    Process {
        id: detectDownloadProc
        // no `curl`: the shell itself (weather, favicons, AI, media art) and scripts run curl all the time, so
        // the warning showed for nothing. Downloaders + partial browser downloads only.
        command: ["bash", "-c", "pidof wget aria2c yt-dlp || ls \"$1\" | grep -qE '\\.(crdownload|part)$'", "x", FileUtils.trimFileProtocol(Directories.downloads)]
        onExited: (exitCode, exitStatus) => {
            root.downloadRunning = (exitCode === 0);
        }
    }
}
