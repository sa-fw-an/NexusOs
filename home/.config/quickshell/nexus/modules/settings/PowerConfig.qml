import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import Quickshell.Services.UPower
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.components

SettingsPage {
    id: page
    title: Translation.tr("Power")

    readonly property var hs: HyprSettings
    readonly property bool profilesOk: Battery.profilesKnown
    Component.onCompleted: Battery.checkProfiles()
    onLookedAgain: Battery.checkProfiles()
    Timer { running: page.visible && !Battery.profilesKnown; interval: 2000; repeat: true; onTriggered: Battery.checkProfiles() }
    property int shutsDownAt: 0
    Process {
        running: true
        command: ["bash", "-c", 'busctl call org.freedesktop.UPower /org/freedesktop/UPower org.freedesktop.UPower GetCriticalAction 2>/dev/null; '
            + 'cat /etc/UPower/UPower.conf /etc/UPower/UPower.conf.d/*.conf 2>/dev/null | sed -n "s/^PercentageAction=//p" | tail -n 1']
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.trim().split("\n");
                page.shutsDownAt = /PowerOff/.test(l[0]) ? Math.round(Number(l[1])) || 0 : 0;
            }
        }
    }
    readonly property var dev: UPower.displayDevice

    function duration(seconds) {
        if (!seconds || seconds <= 0) return "";
        const tm = Math.max(1, Math.round(seconds / 60)), h = Math.floor(tm / 60), m = tm % 60; // 59.5 min read "1 h 60 min"
        return h > 0 ? (m > 0 ? `${h} h ${m} min` : `${h} h`) : `${m} min`;
    }

    readonly property string batteryState: {
        if (!Battery.available) return "";
        const t = Battery.isCharging ? page.duration(Battery.timeToFull) : page.duration(Battery.timeToEmpty);
        if (Battery.isCharging) return t ? Translation.tr("Charging · %1 until full").arg(t) : Translation.tr("Charging");
        if (Battery.onAc) return UPower.displayDevice.state === UPowerDeviceState.FullyCharged ? Translation.tr("Fully charged")
            : Translation.tr("Plugged in, not charging"); // held at a limit; same words as the dashboard and the bar
        return t ? Translation.tr("%1 remaining").arg(t) : Translation.tr("On battery");
    }

    readonly property var timeoutOptions: [
        { label: Translation.tr("1 minute"), value: 60 }, { label: Translation.tr("2 minutes"), value: 120 }, { label: Translation.tr("3 minutes"), value: 180 },
        { label: Translation.tr("5 minutes"), value: 300 }, { label: Translation.tr("10 minutes"), value: 600 }, { label: Translation.tr("15 minutes"), value: 900 },
        { label: Translation.tr("20 minutes"), value: 1200 }, { label: Translation.tr("30 minutes"), value: 1800 }, { label: Translation.tr("1 hour"), value: 3600 },
        { label: Translation.tr("Never"), value: 0 }
    ]
    function withCurrent(value) {
        const opts = page.timeoutOptions.slice();
        if (!opts.some(o => o.value === value)) opts.splice(opts.length - 1, 0, { label: page.duration(value), value: value });
        return opts;
    }

    SettingsGroup {
        title: Translation.tr("Battery")
        visible: Battery.available
        SettingsRow {
            title: `${Math.round(Battery.percentage * 100)}%`
            subtitle: page.batteryState
            belowContent: StyledProgressBar {
                Layout.fillWidth: true
                value: Battery.percentage
                highlightColor: Battery.isLow && !Battery.isCharging ? Appearance.m3colors.m3error : Appearance.colors.colPrimary
            }
        }
        SettingsRow {
            visible: Battery.health > 0
            title: Translation.tr("Battery health")
            subtitle: Battery.fullEnergy > 0
                ? Translation.tr("Full, it holds %1 Wh. When it was new, it held %2 Wh.").arg(Battery.fullEnergy.toFixed(0)).arg((Battery.fullEnergy / Battery.health * 100).toFixed(0))
                : Translation.tr("How much charge the battery holds compared to when it was new.")
            StyledText {
                text: `${Math.round(Battery.health)}%`
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("Power mode")
        SettingsRow {
            visible: !page.profilesOk
            title: Translation.tr("Power modes aren't available")
            subtitle: Translation.tr("The power profiles service can't be reached. Reinstalling power-profiles-daemon usually fixes this.")
        }
        Repeater {
            model: [
                { label: Translation.tr("Power saver"), value: PowerProfile.PowerSaver, sub: Translation.tr("Lower performance, longer battery life."), show: true },
                { label: Translation.tr("Balanced"), value: PowerProfile.Balanced, sub: Translation.tr("Standard performance and power use."), show: true },
                { label: Translation.tr("Performance"), value: PowerProfile.Performance, sub: Translation.tr("Fast and responsive, uses more power."), show: PowerProfiles.hasPerformanceProfile }
            ].filter(o => o.show && page.profilesOk)
            delegate: SettingsRow {
                id: modeRow
                required property var modelData
                title: modelData.label
                subtitle: modelData.sub
                clickable: true
                onClicked: PowerProfiles.profile = modelData.value
                StyledRadioButton {
                    checked: PowerProfiles.profile === modeRow.modelData.value
                    focusPolicy: Qt.NoFocus
                    onClicked: PowerProfiles.profile = modeRow.modelData.value
                }
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("Power saving")
        CfgSwitch {
            title: Translation.tr("Lighter effects on battery")
            subtitle: Translation.tr("On battery or in power saver, window blur and shadows turn off to save power. Animations and swipes stay smooth.")
            path: "battery.lowPowerEffects"
        }
        CfgSwitch { // GNOME Settings > Power "Automatic Power Saver" (services/Battery.qml)
            title: Translation.tr("Automatic power saver")
            subtitle: Translation.tr("Turns power saver on when the battery is low, and back off when you plug in.")
            path: "battery.autoPowerSaver"
        }
        CfgCombo {
            visible: Battery.available && page.profilesOk
            title: Translation.tr("Power mode on battery")
            subtitle: Translation.tr("Changes when you unplug. The charger brings back the mode you had there.")
            path: "battery.profileOnBattery"
            options: [
                { label: Translation.tr("Don't change"), value: "keep" },
                { label: Translation.tr("Balanced"), value: "balanced" },
                { label: Translation.tr("Power saver"), value: "power-saver" }
            ]
        }
        CfgSwitch {
            visible: Battery.available
            title: Translation.tr("Dim the screen on battery")
            subtitle: Translation.tr("A little darker when you unplug. The charger brings back the brightness you had there.")
            path: "battery.dimOnBattery"
        }
        SettingsRow {
            title: Translation.tr("Screen blank")
            subtitle: Translation.tr("Turn the screen off after this long without activity.")
            SettingsComboBox {
                implicitWidth: 180
                options: page.withCurrent(page.hs.idle.blank)
                current: page.hs.idle.blank
                onSelected: v => page.hs.setIdle("blank", v)
            }
        }
        SettingsRow {
            visible: SessionWarnings.sleepOff
            title: Translation.tr("Sleep")
            subtitle: Translation.tr("Server mode is on: the laptop never sleeps or hibernates, on battery or charger, so SSH and Remote Desktop always respond.")
            dimmed: false // says how it is; nothing to switch
            StyledText {
                text: Translation.tr("Never")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
        }
        SettingsRow {
            visible: page.shutsDownAt > 0
            title: Translation.tr("When the battery is almost empty")
            subtitle: Translation.tr("Shuts down cleanly at %1% to protect the battery.").arg(page.shutsDownAt)
            dimmed: false // says how it is; nothing to switch
            StyledText {
                text: Translation.tr("Shut down")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
        }
        SettingsRow {
            visible: SessionWarnings.sleepOff // otherwise closing the lid may put the computer to sleep
            title: Translation.tr("When the lid is closed")
            subtitle: Translation.tr("Everything keeps running. With an external display connected, it is used alone.")
            dimmed: false // says how it is; nothing to switch
            StyledText {
                text: Translation.tr("Screen off")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("Battery warnings")
        visible: Battery.available
        SettingsSliderRow {
            title: Translation.tr("Low battery warning")
            from: 5; to: 50; stepSize: 1
            formatValue: v => `${Math.round(v)}%`
            value: Config.options.battery.low
            // the critical level stays below the low level (it could be set above it)
            onMoved: v => {
                Config.options.battery.low = Math.round(v);
                if (Config.options.battery.critical >= Config.options.battery.low) Config.options.battery.critical = Math.max(1, Config.options.battery.low - 1);
            }
            control: StyledText {
                text: `${Config.options.battery.low}%`
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colSubtext
            }
        }
        SettingsSliderRow {
            title: Translation.tr("Critical battery warning")
            from: 1; to: 25; stepSize: 1
            formatValue: v => `${Math.round(v)}%`
            value: Config.options.battery.critical
            onMoved: v => Config.options.battery.critical = Math.min(Math.round(v), Config.options.battery.low - 1)
            control: StyledText {
                text: `${Config.options.battery.critical}%`
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colSubtext
            }
        }
        SettingsSwitchRow {
            title: Translation.tr("Full battery notification")
            subtitle: Translation.tr("Let me know when the battery is fully charged.")
            checked: Config.options.battery.full <= 100
            onToggled: v => Config.options.battery.full = v ? 100 : 101
        }
    }
}
