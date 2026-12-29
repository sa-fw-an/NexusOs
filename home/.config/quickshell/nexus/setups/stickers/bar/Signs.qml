import QtQuick
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.ii.bar
import "../theme"

// What is only there while it matters: a recording, a shared screen, a muted microphone, the keyboard layout, updates.
Capsule {
    id: root

    visible: Recording.active || ScreenShare.shown || layout.active || (Audio.source?.audio?.muted ?? false) || Updates.count > 0

    Chip {
        visible: Recording.active
        glyph: "󰑊"
        tint: Theme.indicatorBad
        figure: Recording.time
        tip: Tr.t("Stop recording")
        onClicked: Recording.stop()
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
