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
        id: sleepProc
        running: true
        command: ["systemctl", "show", "-p", "LoadState", "--value", "sleep.target"]
        stdout: StdioCollector { onStreamFinished: root.sleepOff = text.trim() === "masked" }
    }

    function refresh() {
        packageManagerRunning = false;
        downloadRunning = false;
        sleepProc.running = true; // server mode may have been switched since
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
        // A browser that was closed or crashed leaves such a file behind for ever: only one that still grows counts.
        // -x: yt-dlp is a script.
        command: ["bash", "-c", "pidof -x wget aria2c yt-dlp || find \"$1/\" -maxdepth 1 -type f \\( -name '*.crdownload' -o -name '*.part' \\) -mmin -5 2>/dev/null | grep -q .", "x", FileUtils.trimFileProtocol(Directories.downloads)]
        onExited: (exitCode, exitStatus) => {
            root.downloadRunning = (exitCode === 0);
        }
    }
}
