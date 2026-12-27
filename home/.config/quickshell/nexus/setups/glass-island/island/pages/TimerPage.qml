import QtQuick
import QtQuick.Shapes
import qs.services
import "../.."

// The focus timer.
Page {
    id: root
    implicitHeight: 172
    readonly property real share: TimerService.pomodoroSecondsLeft / Math.max(1, TimerService.pomodoroLapDuration)
    Item {
        id: ring
        width: 156; height: 156
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath { strokeColor: root.look.fill; strokeWidth: 8; fillColor: "transparent"; PathAngleArc { centerX: 78; centerY: 78; radiusX: 72; radiusY: 72; sweepAngle: 360 } }
            ShapePath { strokeColor: root.look.accent; strokeWidth: 8; capStyle: ShapePath.RoundCap; fillColor: "transparent"; PathAngleArc { centerX: 78; centerY: 78; radiusX: 72; radiusY: 72; startAngle: -90; sweepAngle: 360 * root.share } }
        }
        Label { look: root.look; anchors.centerIn: parent; text: { const t = Math.max(0, TimerService.pomodoroSecondsLeft); return `${Math.floor(t / 60)}:${String(t % 60).padStart(2, "0")}`; } size: 34; font.weight: Font.DemiBold }
    }
    Column {
        x: 184
        anchors.verticalCenter: ring.verticalCenter
        width: parent.width - x
        spacing: 3
        Label { look: root.look; width: parent.width; text: TimerService.pomodoroBreak ? Translation.tr("Break") : Translation.tr("Focus"); size: 19; font.weight: Font.DemiBold }
        Label { look: root.look; width: parent.width; text: Translation.tr("Round %1 of %2").arg(TimerService.pomodoroCycle + 1).arg(TimerService.cyclesBeforeLongBreak); color: root.look.second }
        Item { width: 1; height: 10 }
        Row {
            spacing: 10
            Press { look: root.look; width: 48; height: 48; on: true; symbol: TimerService.pomodoroRunning ? "pause" : "play_arrow"; symbolSize: 26; name: TimerService.pomodoroRunning ? Translation.tr("Pause") : Translation.tr("Start"); onActivated: TimerService.togglePomodoro() }
            Press { look: root.look; width: 48; height: 48; symbol: "restart_alt"; symbolSize: 22; name: Translation.tr("Reset"); onActivated: TimerService.resetPomodoro() }
        }
    }
}
