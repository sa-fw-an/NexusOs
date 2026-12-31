pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Wayland
import qs
import qs.services
import qs.modules.common
import "screenTime/breaks.js" as Logic

/**
 * Reminders to rest the eyes, to move and to go to bed (Settings > Screen time), all off until they are turned on.
 * The idle monitor says when nobody is there, one timer waits for the next moment: nothing polls. When a break is due and
 * when it has been taken is decided in screenTime/breaks.js, after GNOME Shell.
 */
Singleton {
    id: root

    readonly property var options: Config.options.breaks
    property bool keeper: false // Settings can also run as a program of its own; only the shell reminds
    readonly property bool ready: root.keeper && Config.ready
    readonly property var kinds: !root.ready ? [] : [
        ...(root.options.eyes ? [{ name: "eyes", every: 20 * 60, length: 20, delay: 180 }] : []),
        ...(root.options.move ? [{ name: "move", every: root.options.moveEvery * 60, length: root.options.moveLength * 60, delay: 180 }] : [])
    ]
    readonly property bool away: GlobalStates.screenLocked || idleMonitor.isIdle
    property var state: Logic.start()

    function load() { root.keeper = true; }
    onKindsChanged: root.step()
    onAwayChanged: root.step()

    IdleMonitor {
        id: idleMonitor
        enabled: root.kinds.length > 0
        timeout: Logic.SHORTEST
        respectInhibitors: false // a film keeps the screen on, it does not keep anybody at the keyboard
    }
    ElapsedTimer { id: steady } // stands still while the computer sleeps
    property double looked: 0

    function step() {
        const now = Date.now() / 1000, slept = root.looked > 0 ? now - root.looked - steady.elapsed() : 0;
        steady.restart();
        root.looked = now;
        if (slept <= -Logic.SHORTEST) root.state = Logic.shift(root.state, slept);
        // the lid was shut without the screen being locked: that was a break too
        if (slept >= Logic.SHORTEST && root.state.awaySince === 0) root.state = Object.assign({}, root.state, { awaySince: now - slept });
        const r = Logic.step(root.state, root.kinds, now, root.away);
        root.state = r.s;
        timer.stop();
        if (r.wait > 0) { timer.interval = Math.ceil(r.wait) * 1000; timer.start(); }
        if (r.say === "due" || r.s.told === "") root.done();
        if (r.say === "due") root.tell(r.s.kind);
        else if (r.say === "done" && root.options.sound) Audio.playSystemSound("complete");
    }
    Timer { id: timer; onTriggered: root.step() }

    // what the buttons of the notification do
    function later() { root.state = Logic.later(root.state, root.kinds, Date.now() / 1000); root.step(); }
    function skip() { root.state = Logic.skip(root.state, root.kinds, Date.now() / 1000); root.step(); }

    function tell(kind) {
        const eyes = kind === "eyes";
        root.notify(kind, eyes ? "view-reveal-symbolic" : "appointment-soon", eyes ? Translation.tr("Rest your eyes") : Translation.tr("Time to move"),
            eyes ? Translation.tr("Look at something far away for 20 seconds.") : Translation.tr("Leave the computer for %1 minutes.").arg(root.options.moveLength));
    }
    function notify(kind, icon, title, text) {
        Quickshell.execDetached(["notify-send", "-a", "NexusOS", "-i", icon, "-h", `string:x-nexus-break:${kind}`, "--", title, text]);
    }
    // the break is being taken, was put off or is another one now: its message has nothing more to say
    function done() {
        for (const n of Notifications.list.filter(n => ["eyes", "move"].includes(n.nexusBreak))) Notifications.discardNotification(n.notificationId);
    }

    // ---------------------------------------------------------------- bedtime
    readonly property string bedtime: root.ready && root.options.bed ? root.options.bedTime : ""
    onBedtimeChanged: root.waitForBed()
    function waitForBed() {
        bed.stop();
        const left = Logic.until(new Date(), root.bedtime);
        if (left === 0) return;
        bed.at = Date.now() + left * 1000;
        bed.interval = Math.min(left, 600) * 1000; // a timer stands still while the computer sleeps: it looks again every ten minutes
        bed.start();
    }
    Timer {
        id: bed
        property double at: 0
        onTriggered: {
            const late = Date.now() - bed.at;
            if (late >= 0 && late < 3 * 3600000 && !GlobalStates.screenLocked) root.bedNow();
            root.waitForBed();
        }
    }
    Timer { id: bedAgain; interval: 600000; onTriggered: if (root.bedtime !== "" && !GlobalStates.screenLocked) root.bedNow() }
    function bedNow() { root.notify("bed", "weather-clear-night", Translation.tr("Time for bed"), Translation.tr("It is %1.").arg(DateTime.time)); }
    function bedLater() { bedAgain.restart(); }
}
