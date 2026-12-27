import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.ii.bar
import "../theme"

// What is only there while it matters: a recording, a shared screen, a muted microphone, the keyboard layout, updates.
Capsule {
    id: root

    property string recording: ""
    readonly property real since: root.recording !== "" ? (parseInt(root.recording.split("\t")[0]) || 0) * 1000 : 0
    property real now: 0

    visible: root.since > 0 || ScreenShare.shown || layout.active || (Audio.source?.audio?.muted ?? false) || Updates.count > 0

    FileView { // written by scripts/videos/record.sh while it records
        path: `${Quickshell.env("XDG_RUNTIME_DIR")}/nexus-recording`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.recording = text().trim()
        onLoadFailed: error => {
            root.recording = ""
            if (error === FileViewError.FileNotFound) setText("") // a file that is not there cannot be watched
        }
    }

    Timer {
        running: root.since > 0
        interval: 1000
        repeat: true
        triggeredOnStart: true
        onTriggered: root.now = Date.now()
    }

    Chip {
        readonly property int seconds: Math.max(0, Math.floor((root.now - root.since) / 1000))
        visible: root.since > 0
        glyph: "󰑊"
        tint: Theme.indicatorBad
        figure: `${Math.floor(seconds / 60)}:${String(seconds % 60).padStart(2, "0")}`
        tip: Tr.t("Stop recording")
        onClicked: Quickshell.execDetached(["bash", Directories.recordScriptPath])
    }

    Chip {
        visible: ScreenShare.shown
        glyph: "󱒃"
        tint: Theme.indicatorBad
        tip: ScreenShare.line
        onClicked: ScreenShare.ask()
    }

    Chip {
        visible: Audio.source?.audio?.muted ?? false
        glyph: "󰍭"
        tint: Theme.indicatorWarn
        tip: Tr.t("Microphone muted")
        onClicked: Audio.toggleMicMute()
    }

    HyprlandXkbIndicator {
        id: layout
        visible: active
        anchors.verticalCenter: parent.verticalCenter
        color: Theme.text
    }

    Chip {
        visible: Updates.count > 0
        glyph: "󰏖"
        figure: `${Updates.count}`
        tip: Tr.t("Updates")
        onClicked: Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "settings", "open", "Updates"])
    }
}
