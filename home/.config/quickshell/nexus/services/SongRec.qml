pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.act
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    enum MonitorSource { Monitor, Input }

    property var monitorSource: SongRec.MonitorSource.Monitor
    property int timeoutInterval: Config.options.musicRecognition.interval
    property int timeoutDuration: Config.options.musicRecognition.timeout
    readonly property bool running: recognizeMusicProc.running

    function toggleRunning(running) {
        if (recognizeMusicProc.running && !running === true) root.manuallyStopped = true;
        if (running != undefined) {
            recognizeMusicProc.running = running
        } else {
            recognizeMusicProc.running = !root.running
        }
        musicRecognizedProc.running = false
    }

    function toggleMonitorSource(source) {
        if (source !== undefined) {
            root.monitorSource = source
            return
        }
        root.monitorSource = (root.monitorSource === SongRec.MonitorSource.Monitor) ? SongRec.MonitorSource.Input : SongRec.MonitorSource.Monitor
    }
    function monitorSourceToString(source) {
        if (source === SongRec.MonitorSource.Monitor) {
            return "monitor"
        } else {
            return "input"
        }
    }
    readonly property string monitorSourceString: monitorSourceToString(monitorSource)
    property var recognizedTrack: ({ title:"", subtitle:"", url:""})
    property bool manuallyStopped: false

    function handleRecognition(jsonText) {
        try {
            var obj = JSON.parse(jsonText)
            root.recognizedTrack = {
                title: obj.track.title,
                subtitle: obj.track.subtitle,
                url: obj.track.url
            }
            musicRecognizedProc.running = true
        } catch(e) {
            Quickshell.execDetached(["notify-send", Translation.tr("Couldn't recognise music"), Translation.tr("This song may not be in the Shazam library."), "-a", "Shell"])
        }
    }

    Process {
        id: recognizeMusicProc
        running: false
        command: [`${Directories.scriptPath}/musicRecognition/recognize-music.sh`, "-i", root.timeoutInterval, "-t", root.timeoutDuration, "-s", root.monitorSourceString]
        stdout: StdioCollector {
            id: recognized
            onStreamFinished: {
                if (root.manuallyStopped) {
                    root.manuallyStopped = false
                    return
                }
                if (this.text.trim() !== "") handleRecognition(this.text) // else onExited says why
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0 && recognized.text.trim() === "" && !root.manuallyStopped) root.handleRecognition("");
            if (exitCode === 2) {
                Quickshell.execDetached(["notify-send", Translation.tr("Couldn't recognise music"), root.monitorSource === SongRec.MonitorSource.Monitor
                    ? Translation.tr("There is no sound output to listen to") : Translation.tr("There is no microphone to listen to"), "-a", "Shell"])
            }
            if (exitCode === 3) {
                Quickshell.execDetached(["notify-send", Translation.tr("Couldn't recognise music"), Translation.tr("songrec stopped with an error"), "-a", "Shell"])
            }
            if (exitCode === 1) {
                Quickshell.execDetached(["notify-send", Translation.tr("Couldn't recognise music"), Translation.tr("Make sure you have songrec installed"), "-a", "Shell"])
            }
        }
    }

    Process {
        id: musicRecognizedProc
        running: false
        command: [
            "timeout", "-s", "INT", "600", "notify-send", // INT: notify-send closes its notification, then exits
            "-A", "Shazam",
            "-A", "YouTube",
            "-a", "Shell", "--",
            Translation.tr("Music Recognised"),
            // markup is allowed in this line: "I <3 You" must not lose its end
            (root.recognizedTrack.title + " - " + root.recognizedTrack.subtitle).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                if (this.text === "") return
                if (this.text == 0) {
                    Act.web(root.recognizedTrack.url);
                } else {
                    Qt.openUrlExternally("https://www.youtube.com/results?search_query=" + encodeURIComponent(root.recognizedTrack.title + " - " + root.recognizedTrack.subtitle));
                }
            }
        }
    }
}