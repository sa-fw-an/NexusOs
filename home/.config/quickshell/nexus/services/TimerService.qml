pragma Singleton
pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.modules.common

import Quickshell
import QtQuick

/**
 * Simple Pomodoro time manager.
 */
Singleton {
    id: root

    property int focusTime: Config.options.time.pomodoro.focus
    property int breakTime: Config.options.time.pomodoro.breakTime
    property int longBreakTime: Config.options.time.pomodoro.longBreak
    property int cyclesBeforeLongBreak: Config.options.time.pomodoro.cyclesBeforeLongBreak

    property bool pomodoroRunning: Persistent.states.timer.pomodoro.running
    property bool pomodoroBreak: Persistent.states.timer.pomodoro.isBreak
    property bool pomodoroLongBreak: Persistent.states.timer.pomodoro.isBreak && (pomodoroCycle + 1 == cyclesBeforeLongBreak);
    property int pomodoroLapDuration: pomodoroLongBreak ? longBreakTime : pomodoroBreak ? breakTime : focusTime // This is a binding that's to be kept
    property int pomodoroSecondsLeft: pomodoroLapDuration // Reasonable init value, to be changed
    property int pomodoroCycle: Persistent.states.timer.pomodoro.cycle

    property bool stopwatchRunning: Persistent.states.timer.stopwatch.running
    property int stopwatchTime: 0
    property real stopwatchStart: Persistent.states.timer.stopwatch.start
    property var stopwatchLaps: Persistent.states.timer.stopwatch.laps

    // General
    // what was paused is still there after the shell was started again
    Component.onCompleted: root.restore()
    Connections {
        target: Persistent
        function onReadyChanged() { root.restore(); }
    }
    function restore() {
        if (!Persistent.ready) return;
        root.showPomodoroLeft();
        if (!root.stopwatchRunning) root.stopwatchTime = Persistent.states.timer.stopwatch.time;
    }
    // a lap that has not begun follows its length in the settings
    onPomodoroLapDurationChanged: root.showPomodoroLeft()
    function showPomodoroLeft() {
        if (!Persistent.ready || root.pomodoroRunning) return;
        const left = Persistent.states.timer.pomodoro.left;
        root.pomodoroSecondsLeft = left > 0 ? Math.min(left, root.pomodoroLapDuration) : root.pomodoroLapDuration;
    }

    function getCurrentTimeInSeconds() {  // Pomodoro uses Seconds
        return Math.floor(Date.now() / 1000);
    }

    function getCurrentTimeIn10ms() {  // Stopwatch uses 10ms
        return Math.floor(Date.now() / 10);
    }

    // Pomodoro
    function refreshPomodoro() {
        // The clock was set back: start this lap again instead of counting down from an hour more
        if (Persistent.states.timer.pomodoro.start > getCurrentTimeInSeconds()) Persistent.states.timer.pomodoro.start = getCurrentTimeInSeconds();
        // Switch between work and break
        if (getCurrentTimeInSeconds() >= Persistent.states.timer.pomodoro.start + pomodoroLapDuration) {
            // Reset counts
            Persistent.states.timer.pomodoro.isBreak = !Persistent.states.timer.pomodoro.isBreak;
            Persistent.states.timer.pomodoro.start = getCurrentTimeInSeconds();

            // Send notification
            let notificationMessage;
            if (Persistent.states.timer.pomodoro.isBreak && (pomodoroCycle + 1 == cyclesBeforeLongBreak)) {
                notificationMessage = [Translation.tr("Long break"), Translation.tr("%1 minutes").arg(Math.floor(longBreakTime / 60)), "material:free_breakfast"];
            } else if (Persistent.states.timer.pomodoro.isBreak) {
                notificationMessage = [Translation.tr("Break"), Translation.tr("%1 minutes").arg(Math.floor(breakTime / 60)), "material:free_breakfast"];
            } else {
                notificationMessage = [Translation.tr("Focus"), Translation.tr("%1 minutes").arg(Math.floor(focusTime / 60)), "material:center_focus_strong"];
            }

            // Material glyph as the notification icon (NotificationCard reads "material:<name>"), no emoji
            Quickshell.execDetached(["notify-send", "-a", "Pomodoro", "-i", notificationMessage[2], notificationMessage[0], notificationMessage[1]]);
            if (Config.options.sounds.pomodoro) {
                Audio.playSystemSound("alarm-clock-elapsed")
            }

            if (!pomodoroBreak) {
                Persistent.states.timer.pomodoro.cycle = (Persistent.states.timer.pomodoro.cycle + 1) % root.cyclesBeforeLongBreak;
            }
        }

        pomodoroSecondsLeft = pomodoroLapDuration - (getCurrentTimeInSeconds() - Persistent.states.timer.pomodoro.start);
    }

    // ticks on the wall-clock second (caelestia services/Time.qml: SystemClock precision Seconds)
    // instead of a 200 ms timer: the pomodoro counts whole seconds, so 1 wakeup/s shows every change
    SystemClock {
        id: pomodoroTimer
        enabled: root.pomodoroRunning
        precision: SystemClock.Seconds
        onDateChanged: if (root.pomodoroRunning) root.refreshPomodoro()
    }
    onPomodoroRunningChanged: if (pomodoroRunning) refreshPomodoro()

    function togglePomodoro() {
        // the start time first: `running` refreshes at once, and an old start would end the lap
        if (!pomodoroRunning) Persistent.states.timer.pomodoro.start = getCurrentTimeInSeconds() + pomodoroSecondsLeft - pomodoroLapDuration;
        Persistent.states.timer.pomodoro.left = pomodoroRunning ? pomodoroSecondsLeft : 0;
        Persistent.states.timer.pomodoro.running = !pomodoroRunning;
    }

    function resetPomodoro() {
        Persistent.states.timer.pomodoro.left = 0;
        Persistent.states.timer.pomodoro.running = false;
        Persistent.states.timer.pomodoro.isBreak = false;
        Persistent.states.timer.pomodoro.start = getCurrentTimeInSeconds();
        Persistent.states.timer.pomodoro.cycle = 0;
        refreshPomodoro();
    }

    // Stopwatch
    function refreshStopwatch() {  // Stopwatch stores time in 10ms
        // The clock was set back: go on from the time shown last, not below zero
        // Nothing shown since the start of the shell: the clock may only be late (no network yet), the start stays
        if (Persistent.states.timer.stopwatch.start > getCurrentTimeIn10ms() && stopwatchTime <= 0) return;
        if (Persistent.states.timer.stopwatch.start > getCurrentTimeIn10ms()) Persistent.states.timer.stopwatch.start = getCurrentTimeIn10ms() - stopwatchTime;
        stopwatchTime = getCurrentTimeIn10ms() - stopwatchStart;
    }

    Timer {
        id: stopwatchTimer
        interval: 10
        running: root.stopwatchRunning && GlobalStates.sidebarRightOpen && !GlobalStates.screenLocked // only while it can be seen
        repeat: true
        triggeredOnStart: true
        onTriggered: refreshStopwatch()
    }

    function toggleStopwatch() {
        if (root.stopwatchRunning)
            stopwatchPause();
        else
            stopwatchResume();
    }

    function stopwatchPause() {
        if (root.stopwatchRunning) refreshStopwatch();
        Persistent.states.timer.stopwatch.time = root.stopwatchTime;
        Persistent.states.timer.stopwatch.running = false;
    }

    function stopwatchResume() {
        if (stopwatchTime === 0) Persistent.states.timer.stopwatch.laps = [];
        Persistent.states.timer.stopwatch.start = getCurrentTimeIn10ms() - stopwatchTime;
        Persistent.states.timer.stopwatch.running = true;
    }

    function stopwatchReset() {
        stopwatchTime = 0;
        Persistent.states.timer.stopwatch.time = 0;
        Persistent.states.timer.stopwatch.laps = [];
        Persistent.states.timer.stopwatch.running = false;
    }

    function stopwatchRecordLap() {
        if (!root.stopwatchRunning) return; // the L key asks at any time
        Persistent.states.timer.stopwatch.laps.push(stopwatchTime);
    }
}
