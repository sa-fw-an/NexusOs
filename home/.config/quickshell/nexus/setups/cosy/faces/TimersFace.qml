// From end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), modules/ii/background/widgets/timers/TimerWidget.qml
import QtQuick
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import "../../shapes/faces"

// Focus, stopwatch and countdown: m side by side, l below each other, s the focus timer
Item {
    id: root
    property string size: "m"
    property bool live: true
    property bool preview: false
    readonly property int stopwatch: TimerService.stopwatchTime / 100
    function clock(s: int): string {
        const h = Math.floor(s / 3600), m = Math.floor(s / 60) % 60, two = n => String(n).padStart(2, "0");
        return h > 0 ? `${h}:${two(m)}:${two(s % 60)}` : `${m}:${two(s % 60)}`;
    }
    SystemClock { // the service itself counts only for the sidebar
        enabled: root.live && !root.preview && root.size !== "s" && TimerService.stopwatchRunning
        precision: SystemClock.Seconds
        onDateChanged: TimerService.refreshStopwatch()
    }

    component Tile: Card {
        id: tile
        property int place: 0
        property string icon: ""
        property string value: ""
        property string label: ""
        property string action: ""
        property bool running: false
        property bool touched: false
        property bool usable: true
        property var shape: MaterialShape.Shape.Flower
        property color shapeColor: Appearance.colors.colPrimary
        property color shapeInk: Appearance.colors.colOnPrimary
        property color ink: Appearance.colors.colOnPrimaryContainer
        default property alias more: extra.data
        signal toggled()
        signal cleared()
        width: root.size === "m" ? (root.width - 32) / 3 : root.width
        height: root.size === "l" ? (root.height - 32) / 3 : root.height
        x: root.size === "m" ? place * (width + 16) : 0
        y: root.size === "l" ? place * (height + 16) : 0

        MaterialShapeWrappedMaterialSymbol {
            id: sign
            anchors { right: parent.right; top: parent.top; margins: 14 }
            shape: tile.shape
            color: tile.shapeColor
            colSymbol: tile.shapeInk
            text: tile.running ? "pause" : tile.icon
            iconSize: 24
            padding: 10
            opacity: tile.usable ? 1 : 0.5
            scale: press.pressed ? 0.9 : 1
            Behavior on scale { animation: Appearance.animation.clickBounce.numberAnimation.createObject(this) }
            MouseArea {
                id: press
                anchors.fill: parent
                enabled: tile.usable && !root.preview
                cursorShape: Qt.PointingHandCursor
                Accessible.role: Accessible.Button
                Accessible.name: tile.action
                onClicked: tile.toggled()
            }
        }
        RippleButton {
            x: 12
            y: 16
            visible: tile.touched
            implicitWidth: 36
            implicitHeight: 36
            buttonRadius: 18
            colBackgroundHover: Qt.alpha(tile.ink, 0.12)
            Accessible.name: Translation.tr("Reset")
            onClicked: tile.cleared()
            contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; text: "replay"; iconSize: 20; color: tile.ink }
        }
        Column {
            anchors { left: parent.left; right: parent.right; margins: 16; bottom: parent.bottom; bottomMargin: 14 }
            // with buttons below there is no room to grow
            StyledText { width: parent.width; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 15; text: tile.value; font.pixelSize: extra.height > 0 ? 26 : Appearance.cardPx(26); font.weight: Font.Bold; font.features: ({ "tnum": 1 }); color: tile.ink }
            StyledText { width: parent.width; elide: Text.ElideRight; fontSizeMode: Text.HorizontalFit; minimumPixelSize: 13; text: tile.label; font.pixelSize: Appearance.cardPx(15); color: tile.ink; opacity: 0.75 }
            Item { id: extra; width: parent.width; height: childrenRect.height }
        }
    }

    Tile {
        icon: TimerService.pomodoroBreak ? "coffee" : "visibility"
        value: root.clock(TimerService.pomodoroSecondsLeft)
        label: TimerService.pomodoroBreak ? Translation.tr("Break") : Translation.tr("Focus")
        action: Translation.tr("Focus")
        running: TimerService.pomodoroRunning
        touched: running || TimerService.pomodoroBreak || TimerService.pomodoroSecondsLeft < TimerService.pomodoroLapDuration
        shapeColor: Appearance.colors.colTertiary
        shapeInk: Appearance.colors.colOnTertiary
        onToggled: TimerService.togglePomodoro()
        onCleared: TimerService.resetPomodoro()
    }
    Tile {
        visible: root.size !== "s"
        place: 1
        icon: "timer"
        value: root.clock(root.stopwatch)
        label: Translation.tr("Stopwatch")
        action: label
        running: TimerService.stopwatchRunning
        touched: running || TimerService.stopwatchTime > 0
        shape: MaterialShape.Shape.Sunny
        shapeColor: Appearance.colors.colSecondary
        shapeInk: Appearance.colors.colOnSecondary
        onToggled: TimerService.toggleStopwatch()
        onCleared: TimerService.stopwatchReset()
    }
    Tile {
        id: third
        visible: root.size !== "s"
        place: 2
        icon: "hourglass_top"
        value: root.clock(Countdown.left)
        label: Translation.tr("Countdown")
        action: label
        running: Countdown.running
        touched: Countdown.left > 0
        usable: Countdown.left > 0
        shape: MaterialShape.Shape.Bun
        onToggled: Countdown.toggle()
        onCleared: Countdown.reset()
        Row {
            topPadding: Appearance.fontScale > 1 ? 2 : 6
            spacing: 6
            Repeater {
                model: [1, 5]
                RippleButton {
                    required property int modelData
                    implicitWidth: (third.width - 32 - 6) / 2
                    implicitHeight: 26
                    buttonRadius: 13
                    colBackground: Qt.alpha(third.ink, 0.12)
                    colBackgroundHover: Qt.alpha(third.ink, 0.2)
                    Accessible.name: Translation.tr("%1 more minutes").arg(modelData)
                    onClicked: Countdown.add(modelData)
                    contentItem: StyledText { horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; text: `+${parent.modelData}m`; font.pixelSize: Appearance.cardPx(12); font.weight: Font.DemiBold; color: third.ink }
                }
            }
        }
    }
}
