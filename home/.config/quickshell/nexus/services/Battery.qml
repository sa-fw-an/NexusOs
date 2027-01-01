pragma Singleton

import qs.services
import qs.services.battery
import qs.modules.common
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import QtQuick
import "../modules/common/power/autopower.js" as AutoPower

Singleton {
    id: root
    property bool available: UPower.displayDevice.isLaptopBattery
    property var chargeState: UPower.displayDevice.state
    property bool isCharging: chargeState == UPowerDeviceState.Charging
    property bool isPluggedIn: isCharging || chargeState == UPowerDeviceState.PendingCharge
    // macOS plug glyph when full on AC: on mains power, charging or not (full / held at a limit)
    property bool onAc: available && (line.online ?? (isPluggedIn || !UPower.onBattery))
    PowerLine { id: line; onComingChanged: line.coming ? root.acComing() : root.acGaveUp() }
    property real percentage: UPower.displayDevice?.percentage ?? 1
    readonly property bool allowAutomaticSuspend: Config.options.battery.automaticSuspend
    readonly property bool soundEnabled: Config.options.sounds.battery

    // not before the settings are read: automatic sleep may be off in them, and is on by default
    property bool isLow: Config.ready && available && (percentage <= Config.options.battery.low / 100)
    property bool isCritical: Config.ready && available && (percentage <= Config.options.battery.critical / 100)
    property bool isSuspending: Config.ready && available && (percentage <= Config.options.battery.suspend / 100)
    property bool isFull: Config.ready && available && (percentage >= Config.options.battery.full / 100)

    // "not charging" means running on the battery. Plugged in but held (charge limit, pending charge,
    // a weak charger) is not a reason to warn (GNOME gsd-power warns on discharge only).
    property bool isLowAndNotCharging: isLow && !onAc
    property bool isCriticalAndNotCharging: isCritical && !onAc
    property bool isSuspendingAndNotCharging: allowAutomaticSuspend && isSuspending && !onAc
    property bool isFullAndCharging: isFull && isCharging

    property real energyRate: UPower.displayDevice.changeRate
    property real timeToEmpty: UPower.displayDevice.timeToEmpty
    property real timeToFull: UPower.displayDevice.timeToFull

    // what a full charge holds today (Wh), 0 = not known
    readonly property real fullEnergy: UPower.devices.values.find(d => d.isLaptopBattery && d.healthSupported)?.energyCapacity ?? 0
    property real health: (function() {
        const devList = UPower.devices.values;
        for (let i = 0; i < devList.length; ++i) {
            const dev = devList[i];
            if (dev.isLaptopBattery && dev.healthSupported) {
                const health = dev.healthPercentage;
                if (health === 0) {
                    return 0.01;
                } else if (health < 1) {
                    return health * 100;
                } else {
                    return health;
                }
            }
        }
        return 0;
    })()


    // PowerProfiles.profile is "Balanced" as well when no power service runs, and there is no flag for that: ask at the
    // start (again if the service is late) and whenever a view with the power mode opens. true = it has answered.
    // Quickshell connects once, at its own start: without the service then, a mode chosen later would do nothing until the
    // shell restarts. So a late answer only counts when Quickshell shows something it can only have from the service.
    property bool profilesKnown: false
    property bool profilesLinked: false
    function checkProfiles() { profilesProc.running = true; }
    Process {
        id: profilesProc
        running: true
        command: ["sh", "-c", "exec busctl get-property org.freedesktop.UPower.PowerProfiles /org/freedesktop/UPower/PowerProfiles org.freedesktop.UPower.PowerProfiles ActiveProfile >/dev/null 2>&1"]
        onExited: code => {
            if (code === 0 && (!late.asked || PowerProfiles.hasPerformanceProfile || PowerProfiles.profile !== PowerProfile.Balanced)) root.profilesLinked = true;
            late.asked = true;
            root.profilesKnown = code === 0 && root.profilesLinked;
            if (!root.profilesKnown && late.tries++ < 5) late.restart();
        }
    }
    Timer { id: late; property int tries: 0; property bool asked: false; interval: 10000; onTriggered: root.checkProfiles() }

    // Power mode and brightness follow the charger (Settings > Power). On battery the mode goes down to the chosen one, at
    // the low level to Power Saver (GNOME "Automatic Power Saver"), and on the charger the one it had there comes back,
    // whatever was picked on battery. The decisions are in modules/common/power/autopower.js.
    readonly property bool autoPowerSaver: Config.options?.battery?.autoPowerSaver ?? true
    readonly property var memory: Persistent.states.battery // on disk: a restart on battery must not forget the way back
    readonly property var modes: ({ "power-saver": PowerProfile.PowerSaver, "balanced": PowerProfile.Balanced, "performance": PowerProfile.Performance })
    readonly property bool autoReady: Config.ready && Persistent.ready && available
    readonly property var panel: Brightness.monitors.find(m => m.internal && m.ready) ?? null // none with the lid closed: then later
    readonly property string autoKey: [autoReady, panel !== null, onAc, isLowAndNotCharging, autoPowerSaver, Config.options?.battery?.profileOnBattery,
        Config.options?.battery?.dimOnBattery, profilesKnown].join()
    onAutoKeyChanged: autoSettle.restart()
    Timer { // a loose plug or a charger that lets go for a moment must not switch anything
        id: autoSettle
        interval: 4000
        onTriggered: {
            if (!root.autoReady) return;
            root.followPowerMode();
            root.followBrightness();
            root.modeThen = "";
            if (root.panel) root.brightnessThen = 0; // else it still has to be decided
            root.settled = true;
        }
    }
    // What was set when the plug moved is noted at once, the switching waits for autoSettle
    property bool settled: false // at the start the services report one after the other: nothing moved
    property string modeThen: ""
    property real brightnessThen: 0
    Connections { // (onOnAcChanged itself is taken by the plug sound below)
        target: root
        function onOnAcChanged() {
            if (!root.settled) return;
            if (root.profilesKnown) {
                const m = AutoPower.moved(!root.onAc, root.currentMode(), root.modeThen, { set: root.memory.modeSet, before: root.memory.modeBefore }, "");
                root.memory.modeSet = m.set;
                root.memory.modeBefore = m.before;
                root.modeThen = m.then;
            }
            if (root.panel) root.noteBrightness();
            else if (root.onAc) root.brightnessThen = 0; // not known before the panel is back
        }
        function onPanelChanged() { if (root.settled && root.panel && (root.brightnessThen === 0 || !root.onAc && root.memory.dimSet >= 0)) root.noteBrightness(); }
    }
    function noteBrightness() {
        const m = AutoPower.moved(!root.onAc, root.panel.brightness, root.brightnessThen, { set: root.memory.dimSet, before: root.memory.dimBefore }, 0);
        root.memory.dimSet = m.set;
        root.memory.dimBefore = m.before;
        root.brightnessThen = !root.onAc && m.set < 0 ? root.panel.brightness : m.then;
    }
    // Performance keeps the processor at full clock even with nothing to do. While every screen is off it goes down to Balanced,
    // and comes back with the first one. `resting` is on disk: a restart in between must not forget it, and the service keeps Balanced.
    readonly property bool dark: !HyprlandData.screensOn && (onAc || !available)
    readonly property string restKey: [Persistent.ready, profilesKnown, dark].join()
    onRestKeyChanged: {
        rest.stop();
        if (!Persistent.ready || !root.profilesKnown) return;
        if (root.dark) rest.start();
        else if (root.memory.resting) PowerProfiles.profile = PowerProfile.Performance;
    }
    Timer {
        id: rest
        interval: 60000
        onTriggered: if (PowerProfiles.profile === PowerProfile.Performance) {
            root.memory.resting = true;
            PowerProfiles.profile = PowerProfile.Balanced;
        }
    }
    Connections {
        target: PowerProfiles
        function onProfileChanged() { if (root.profilesKnown && PowerProfiles.profile !== PowerProfile.Balanced) root.memory.resting = false; }
    }
    function currentMode() { return root.memory.resting ? "performance" : Object.keys(root.modes).find(k => root.modes[k] === PowerProfiles.profile) ?? "balanced"; }
    function followPowerMode() {
        if (!root.profilesKnown) return;
        const r = AutoPower.profile({ onBattery: !root.onAc, low: root.isLow, autoSaver: root.autoPowerSaver,
            onBatteryMode: Config.options.battery.profileOnBattery, mode: root.currentMode(), then: root.modeThen }, { set: root.memory.modeSet, before: root.memory.modeBefore });
        root.memory.modeSet = r.set;
        root.memory.modeBefore = r.before;
        if (r.mode in root.modes) PowerProfiles.profile = root.modes[r.mode];
    }
    function followBrightness() {
        const panel = root.panel;
        if (!panel) { // lid closed: the charger's brightness is owed until the panel is back
            if (root.onAc && root.memory.dimBefore > 0) root.memory.dimSet = -1;
            return;
        }
        const r = AutoPower.dim({ onBattery: !root.onAc, enabled: Config.options.battery.dimOnBattery, percent: Config.options.battery.dimPercent,
            brightness: panel.brightness, then: root.brightnessThen }, { set: root.memory.dimSet, before: root.memory.dimBefore });
        root.memory.dimSet = r.set;
        root.memory.dimBefore = r.before;
        if (r.brightness > 0) panel.setBrightness(r.brightness);
    }

    onIsLowAndNotChargingChanged: {
        if (!root.available || !isLowAndNotCharging) return;
        if (root.percentage <= Config.options.battery.critical / 100) return; // that one says it
        Quickshell.execDetached([
            "notify-send", 
            Translation.tr("Battery low"),
            root.autoPowerSaver && root.profilesKnown
                ? Translation.tr("%1% left. Power saver is on until you plug in.").arg(Math.round(root.percentage * 100))
                : Translation.tr("%1% left. Plug in soon.").arg(Math.round(root.percentage * 100)),
            "-u", "normal", // GNOME: low = normal, only critical stays on screen
            "-i", "battery-caution",
            "-a", "Shell",
            "--hint=int:transient:1",
        ])

        if (root.soundEnabled) Audio.playSystemSound("dialog-warning");
    }

    onIsCriticalAndNotChargingChanged: {
        if (!root.available || !isCriticalAndNotCharging) return;
        Quickshell.execDetached([
            "notify-send", 
            Translation.tr("Battery critically low"),
            // the real action: UPower powers off at PercentageAction (2 %, Settings > Power) unless suspend is on
            root.allowAutomaticSuspend
                ? Translation.tr("%1% left. Plug in now: the laptop sleeps at %2%.").arg(Math.round(root.percentage * 100)).arg(Config.options.battery.suspend)
                : Translation.tr("%1% left. Plug in now: the laptop shuts down at 2%.").arg(Math.round(root.percentage * 100)),
            "-u", "critical",
            "-i", "battery-empty",
            "-a", "Shell",
            "--hint=int:transient:1",
        ]);

        if (root.soundEnabled) Audio.playSystemSound("suspend-error");
    }

    onIsSuspendingAndNotChargingChanged: {
        if (root.available && isSuspendingAndNotCharging) {
            Quickshell.execDetached(["bash", "-c", `systemctl suspend || loginctl suspend`]);
        }
    }

    onIsFullAndChargingChanged: {
        if (!root.available || !isFullAndCharging) return;
        Quickshell.execDetached([
            "notify-send",
            Translation.tr("Battery full"),
            Translation.tr("You can unplug the charger."),
            "-i", "battery-full-charged",
            "-a", "Shell",
            "--hint=int:transient:1",
        ]);

        if (root.soundEnabled) Audio.playSystemSound("complete");
    }

    // Follows the AC line, not the charge state. The first settled value is only remembered: the services
    // answer after start-up, so every shell start would otherwise sound like plugging in.
    property bool acKnown: false
    property bool lastOnAc: false
    onAvailableChanged: if (!root.acKnown) acSettle.restart()
    Component.onCompleted: acSettle.restart()
    onOnAcChanged: root.acKnown ? root.acMoved() : acSettle.restart()
    Timer {
        id: acSettle
        interval: 1500
        onTriggered: {
            if (!root.available) return;
            root.lastOnAc = root.onAc;
            root.acKnown = true;
        }
    }
    // at once; a loose plug that goes in and out is heard once, and where it ends up is heard after that
    signal plugMoved(bool plugged)
    function acMoved() {
        if (root.onAc) acExpected.stop();
        if (acQuiet.running || acExpected.running || !root.available || root.onAc === root.lastOnAc) return;
        root.tell(root.onAc);
    }
    function tell(plugged: bool): void {
        root.lastOnAc = plugged;
        acQuiet.restart();
        root.plugMoved(plugged);
        if (root.soundEnabled) Audio.playSystemSound(plugged ? "power-plug" : "power-unplug");
    }
    Timer { id: acQuiet; interval: 1000; onTriggered: root.acMoved() }
    // USB-C: heard when the port begins to take power. A charger too weak for this computer never becomes its mains
    function acComing() {
        if (!root.acKnown || !root.available || root.onAc || root.lastOnAc || acQuiet.running) return;
        acExpected.restart();
        root.tell(true);
    }
    function acGaveUp() {
        if (!acExpected.running) return;
        acExpected.stop();
        root.lastOnAc = root.onAc;
    }
    Timer { id: acExpected; interval: 3000; onTriggered: root.lastOnAc = root.onAc }
}
