// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/nihil/focus/NihilFocus.qml): the focus timer and the stopwatch.
import QtQuick
import Quickshell
import qs.services
import ".."

Item {
    id: root
    property bool live: false
    function clock(s) { const t = Math.max(0, Math.floor(s)); return (t >= 3600 ? `${Math.floor(t / 3600)}:${String(Math.floor(t / 60) % 60).padStart(2, "0")}` : `${Math.floor(t / 60)}`) + `:${String(t % 60).padStart(2, "0")}`; }
    SystemClock { enabled: root.visible && TimerService.stopwatchRunning; precision: SystemClock.Seconds; onDateChanged: TimerService.refreshStopwatch() }
    Head { id: head; title: Translation.tr("Focus") }
    Item {
        id: ring
        x: 20
        anchors.verticalCenter: parent.verticalCenter
        width: 290; height: 290
        readonly property int marks: 72
        readonly property real share: TimerService.pomodoroSecondsLeft / Math.max(1, TimerService.pomodoroLapDuration)
        Repeater {
            model: ring.marks
            Rectangle {
                required property int index
                readonly property bool lit: index < Math.ceil(ring.share * ring.marks)
                x: ring.width / 2 - 1; y: 0
                width: 2.5; height: index % 6 === 0 ? 16 : 11; radius: 1
                color: lit ? Look.ink : Look.fillHover
                transform: Rotation { origin.x: 1; origin.y: ring.height / 2; angle: index * 360 / ring.marks }
            }
        }
        Column {
            anchors.centerIn: parent
            spacing: 2
            Words { anchors.horizontalCenter: parent.horizontalCenter; text: root.clock(TimerService.pomodoroSecondsLeft); size: 58; figures: true; font.weight: Font.Light }
            Words { anchors.horizontalCenter: parent.horizontalCenter; text: TimerService.pomodoroBreak ? Translation.tr("Break") : Translation.tr("Round %1 of %2").arg(TimerService.pomodoroCycle + 1).arg(TimerService.cyclesBeforeLongBreak); size: 13; color: Look.second }
        }
    }
    Column {
        x: 370
        width: parent.width - x
        anchors.verticalCenter: parent.verticalCenter
        spacing: 26
        Column {
            width: parent.width
            spacing: 12
            Words { width: parent.width; text: TimerService.pomodoroBreak ? Translation.tr("Time for a break") : Translation.tr("One thing at a time"); size: 20; wrapMode: Text.Wrap }
            Words { width: parent.width; text: Translation.tr("%1 min of work, %2 min of rest").arg(Math.round(TimerService.focusTime / 60)).arg(Math.round(TimerService.breakTime / 60)); size: 13; color: Look.second; wrapMode: Text.Wrap }
            Row {
                spacing: 8
                Key { height: 40; on: true; icon: TimerService.pomodoroRunning ? "pause" : "play"; iconSize: 15; text: TimerService.pomodoroRunning ? Translation.tr("Pause") : Translation.tr("Start"); onPressed: TimerService.togglePomodoro() }
                Key { width: 40; height: 40; icon: "restart"; iconSize: 16; name: Translation.tr("Reset"); onPressed: TimerService.resetPomodoro() }
            }
        }
        Rectangle { width: parent.width; height: 1; color: Look.line }
        Column {
            width: parent.width
            spacing: 10
            Words { text: Translation.tr("Stopwatch"); size: 13; color: Look.second }
            Words { text: root.clock(TimerService.stopwatchTime / 100); size: 34; figures: true; font.weight: Font.Light }
            Row {
                spacing: 8
                Key { icon: TimerService.stopwatchRunning ? "pause" : "play"; iconSize: 14; text: TimerService.stopwatchRunning ? Translation.tr("Pause") : Translation.tr("Start"); onPressed: TimerService.toggleStopwatch() }
                Key { icon: "restart"; iconSize: 15; name: Translation.tr("Reset"); onPressed: TimerService.stopwatchReset() }
            }
        }
    }
}
