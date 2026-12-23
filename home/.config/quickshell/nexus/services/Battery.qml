pragma Singleton

import qs.services
import qs.modules.common
import Quickshell
import Quickshell.Services.UPower
import QtQuick

Singleton {
    id: root
    property bool available: UPower.displayDevice.isLaptopBattery
    property var chargeState: UPower.displayDevice.state
    property bool isCharging: chargeState == UPowerDeviceState.Charging
    property bool isPluggedIn: isCharging || chargeState == UPowerDeviceState.PendingCharge
    // macOS plug glyph when full on AC: on mains power, charging or not (full / held at a limit)
    property bool onAc: available && (isPluggedIn || !UPower.onBattery)
    property real percentage: UPower.displayDevice?.percentage ?? 1
    readonly property bool allowAutomaticSuspend: Config.options.battery.automaticSuspend
    readonly property bool soundEnabled: Config.options.sounds.battery

    property bool isLow: available && (percentage <= Config.options.battery.low / 100)
    property bool isCritical: available && (percentage <= Config.options.battery.critical / 100)
    property bool isSuspending: available && (percentage <= Config.options.battery.suspend / 100)
    property bool isFull: available && (percentage >= Config.options.battery.full / 100)

    // "not charging" means running on the battery. Plugged in but held (charge limit, pending charge,
    // a weak charger) is not a reason to warn (GNOME gsd-power warns on discharge only).
    property bool isLowAndNotCharging: isLow && !onAc
    property bool isCriticalAndNotCharging: isCritical && !onAc
    property bool isSuspendingAndNotCharging: allowAutomaticSuspend && isSuspending && !onAc
    property bool isFullAndCharging: isFull && isCharging

    property real energyRate: UPower.displayDevice.changeRate
    property real timeToEmpty: UPower.displayDevice.timeToEmpty
    property real timeToFull: UPower.displayDevice.timeToFull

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


    // Automatic power saver (GNOME Settings > Power, gsd-power "power-saver-profile-on-low-battery", on by
    // default): at the low level on battery the Power Saver profile goes on, and the previous profile comes back
    // when the laptop is plugged in. A profile picked by hand meanwhile is kept.
    readonly property bool autoPowerSaver: Config.options?.battery?.autoPowerSaver ?? true
    readonly property bool autoSaverWanted: available && autoPowerSaver && isLowAndNotCharging
    PersistentProperties { // a shell reload while the battery is low must not forget the profile to go back to
        id: kept
        reloadableId: "nexusBattery"
        property int savedProfile: -1
    }
    onAutoSaverWantedChanged: {
        if (autoSaverWanted) {
            if (PowerProfiles.profile !== PowerProfile.PowerSaver) {
                kept.savedProfile = PowerProfiles.profile;
                PowerProfiles.profile = PowerProfile.PowerSaver;
            }
        } else if (kept.savedProfile >= 0) {
            if (PowerProfiles.profile === PowerProfile.PowerSaver) PowerProfiles.profile = kept.savedProfile;
            kept.savedProfile = -1;
        }
    }

    onIsLowAndNotChargingChanged: {
        if (!root.available || !isLowAndNotCharging) return;
        Quickshell.execDetached([
            "notify-send", 
            Translation.tr("Battery low"),
            root.autoPowerSaver
                ? Translation.tr("%1% left. Power Saver is on until you plug in.").arg(Math.round(root.percentage * 100))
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

    // Follows the AC line, not the charge state. The first settled value is only remembered: UPower
    // answers after start-up, so every shell start would otherwise sound like plugging in.
    property bool acKnown: false
    property bool lastOnAc: false
    onAvailableChanged: acSettle.restart()
    onOnAcChanged: acSettle.restart()
    Timer {
        id: acSettle
        interval: 1500
        onTriggered: {
            if (!root.available) return;
            const changed = root.acKnown && root.onAc !== root.lastOnAc;
            root.acKnown = true;
            root.lastOnAc = root.onAc;
            if (changed && root.soundEnabled) Audio.playSystemSound(root.onAc ? "power-plug" : "power-unplug");
        }
    }
}
