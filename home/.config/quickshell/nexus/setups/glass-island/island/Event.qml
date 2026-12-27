import QtQuick
import qs.services
import qs.services.island
import qs.modules.common
import qs.modules.common.motion
import ".."

// One event of services/island, told inside the island.
Item {
    id: root
    required property Look look
    property var event: null
    readonly property color tone: event?.accent === "error" ? look.danger : event?.accent === "tertiary" ? Appearance.colors.colTertiary : look.accent
    readonly property bool live: event?.live === "timer" && TimerService.pomodoroRunning
    readonly property string words: {
        if (!live) return event?.subtitle ?? "";
        const t = Math.max(0, TimerService.pomodoroSecondsLeft);
        return `${Math.floor(t / 60)}:${String(t % 60).padStart(2, "0")}`;
    }
    readonly property real level: live ? TimerService.pomodoroSecondsLeft / Math.max(1, TimerService.pomodoroLapDuration) : event?.value ?? -1
    readonly property bool line: level >= 0 && (event?.slider || event?.fill || live)
    implicitWidth: 16 + 34 + 12 + Math.max(name.implicitWidth, words !== "" && !line ? sub.implicitWidth : 0, line ? 210 : 0) + (action.visible ? action.width + 12 : 0) + 22
    Rectangle {
        id: disc
        x: 16
        anchors.verticalCenter: parent.verticalCenter
        width: 34; height: 34; radius: 17
        color: Qt.alpha(root.tone, 0.2)
        Symbol { anchors.centerIn: parent; look: root.look; text: root.event?.icon ?? ""; size: 19; fill: 1; color: root.tone }
    }
    Column {
        anchors { left: disc.right; leftMargin: 12; right: action.visible ? action.left : parent.right; rightMargin: action.visible ? 12 : 22; verticalCenter: parent.verticalCenter }
        spacing: root.line ? 6 : 0
        Item {
            width: parent.width
            height: name.height
            Label { id: name; look: root.look; width: parent.width - (root.line ? sub2.width + 8 : 0); text: root.event?.title ?? ""; size: 13.5; font.weight: Font.DemiBold }
            Label { id: sub2; look: root.look; visible: root.line; anchors.right: parent.right; text: root.words; size: 12.5; color: root.look.second }
        }
        Label { id: sub; look: root.look; visible: !root.line && text !== ""; width: parent.width; text: root.words; size: 12.5; color: root.look.second }
        Rectangle {
            visible: root.line
            width: parent.width; height: 5; radius: 3
            color: root.look.fill
            Rectangle { height: 5; radius: 3; color: root.tone; width: Math.max(5, parent.width * Math.min(1, root.level)); Behavior on width { Anim { type: Anim.FastSpatial } } }
        }
    }
    Press {
        id: action
        visible: !!root.event?.action?.label
        look: root.look
        anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
        width: say.implicitWidth + 24; height: 28
        name: say.text
        onActivated: DynamicIsland.runAction()
        Label { id: say; look: root.look; anchors.centerIn: parent; text: root.event?.action?.label ?? ""; size: 12.5; font.weight: Font.DemiBold }
    }
}
