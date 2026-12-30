// From end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), services/TimerService.qml
pragma Singleton
import QtQuick
import Quickshell
import qs.services
import qs.modules.common

// Minutes added by hand, counted down to a notification
Singleton {
    id: root
    readonly property bool running: Kept.end > 0
    property real left: Kept.left // s

    function add(minutes: int): void {
        if (root.running) { Kept.end += minutes * 60000; root.look(); }
        else root.left = Kept.left += minutes * 60;
    }
    function toggle(): void {
        if (root.running) { root.look(); if (root.running) { Kept.left = root.left; Kept.end = 0; } }
        else if (Kept.left > 0) { Kept.end = Date.now() + Kept.left * 1000; root.look(); }
    }
    function reset(): void { Kept.end = 0; Kept.left = 0; root.left = 0; }
    function look(): void {
        if (!root.running) return;
        root.left = Math.max(0, Math.ceil((Kept.end - Date.now()) / 1000));
        if (root.left > 0) return;
        root.reset();
        Quickshell.execDetached(["notify-send", "-a", Translation.tr("Timer"), "-i", "material:timer", "-u", "critical", "-t", "0", "-h", "string:x-nexus-reminder:1", Translation.tr("Time is up"), Translation.tr("The countdown has ended")]);
        if (Config.options.sounds.pomodoro) Audio.playSystemSound("alarm-clock-elapsed");
    }
    SystemClock { enabled: root.running; precision: SystemClock.Seconds; onDateChanged: root.look() }
    Component.onCompleted: root.look()
}
