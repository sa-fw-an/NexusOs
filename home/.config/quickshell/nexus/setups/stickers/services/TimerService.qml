pragma Singleton
import QtQuick
import qs.services as Nexus
import "../theme"

QtObject {
    id: root
    readonly property int remaining: Math.max(0, Nexus.TimerService.pomodoroSecondsLeft)
    readonly property int duration: Nexus.TimerService.pomodoroLapDuration
    readonly property bool going: Nexus.TimerService.pomodoroRunning
    readonly property bool running: root.going || root.remaining < root.duration || Nexus.TimerService.pomodoroBreak // started, held or not
    readonly property bool paused: root.running && !root.going
    readonly property real progress: root.running && root.duration > 0 ? root.remaining / root.duration : 0
    readonly property string display: `${Math.floor(root.remaining / 60)}:${String(root.remaining % 60).padStart(2, "0")}`
    readonly property string label: Nexus.TimerService.pomodoroLongBreak ? Tr.t("Long break") : Nexus.TimerService.pomodoroBreak ? Tr.t("Break") : Tr.t("Focus")
    readonly property string state: root.going ? root.label : root.paused ? Tr.t("%1, held").arg(root.label) : Tr.t("ready to focus")
    readonly property string action: root.going ? Tr.t("Hold") : root.running ? Tr.t("Resume") : Tr.t("Start")
    function toggle(): void { Nexus.TimerService.togglePomodoro() }
    function cancel(): void { Nexus.TimerService.resetPomodoro() }
}
