pragma Singleton
import QtQuick
import Quickshell

/**
 * Shared steps of every screenshot and recording: the capture toolbar hands its Selection modes to the area selector
 * (areaRequested), and both use this one timer. While it counts, CaptureCountdown shows the seconds and a Cancel button.
 */
Singleton {
    id: root
    property int left: 0
    property string screenName: ""
    property var argv: []
    readonly property bool counting: root.left > 0

    signal areaRequested(bool record, bool sound, string saveTo, int delay, bool voice)

    // run argv after secs seconds (at once for 0)
    function start(secs: int, screen: string, command: var): void {
        root.cancel();
        if (secs <= 0) { Quickshell.execDetached(command); return; }
        root.argv = command;
        root.screenName = screen;
        root.left = secs;
        tick.restart();
    }
    function cancel(): void {
        tick.stop();
        afterHide.stop();
        root.left = 0;
        root.argv = [];
    }

    Timer {
        id: tick
        interval: 1000
        repeat: true
        onTriggered: {
            root.left--;
            if (root.left <= 0) { stop(); afterHide.restart(); }
        }
    }
    Timer { // the countdown must be off the screen before the picture is taken
        id: afterHide
        interval: 200
        onTriggered: {
            const command = root.argv;
            root.argv = [];
            if (command.length > 0) Quickshell.execDetached(command);
        }
    }
}
