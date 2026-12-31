pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.common.naming
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.components
import qs.modules.settings.components.time

SettingsPage {
    id: page
    title: Translation.tr("Notifications")

    // live Do Not Disturb. Inside the shell: Notifications.silent itself (follows the schedule, quick
    // settings and IPC). Standalone (SettingsPages.inShell false): never touch the Notifications singleton (it would
    // start a second notification server); ask the shell over IPC on open and every 3 s while the page is visible.
    readonly property bool inShell: SettingsPages.inShell
    property bool ipcDnd: false
    readonly property bool dnd: page.inShell ? Notifications.silent : page.ipcDnd
    property var historyApps: []
    property var monitors: []
    readonly property var muted: Config.options.notifications.mutedApps ?? []
    // timed mutes ("Mute for 1 hour" on a notification); { app: until }
    readonly property var timed: (Config.options.notifications.mutedUntil ?? []).filter(m => m?.until > Date.now()).reduce((o, m) => { o[m.app] = m.until; return o; }, {})
    readonly property var apps: [...new Set([...page.historyApps, ...page.muted, ...Object.keys(page.timed)])].filter(a => a && a.length > 0).sort((a, b) => a.localeCompare(b))

    // Do Not Disturb lives in the running shell
    Process {
        id: dndGet
        running: !page.inShell
        command: ["qs", "-c", "nexus", "ipc", "call", "notifications", "dnd"]
        stdout: StdioCollector {
            onStreamFinished: page.ipcDnd = text.trim() === "true"
        }
    }
    Timer {
        running: !page.inShell && page.onScreen
        interval: 3000
        repeat: true
        onTriggered: dndGet.running = true
    }
    function setDnd(on) {
        if (page.inShell) {
            Notifications.silent = on;
            return;
        }
        page.ipcDnd = on;
        Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "notifications", "setDnd", on ? "true" : "false"]);
    }

    FileView {
        path: Directories.notificationsPath
        onLoaded: {
            try {
                page.historyApps = [...new Set(JSON.parse(text()).map(n => n?.appName))];
            } catch (e) {}
        }
    }
    onLookedAgain: monitorsProc.running = true
    Connections { // a display was plugged in or out
        target: Quickshell
        function onScreensChanged() { monitorsProc.running = true; }
    }
    Process {
        id: monitorsProc
        running: true
        command: ["hyprctl", "monitors", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.monitors = JSON.parse(text); // full entries: names via DisplayNames
                } catch (e) {}
            }
        }
    }

    function setMuted(app, mute) {
        const list = page.muted.filter(a => a !== app);
        if (mute) list.push(app);
        Config.options.notifications.mutedApps = list;
        if (page.timed[app]) Config.options.notifications.mutedUntil = Config.options.notifications.mutedUntil.filter(m => m?.app !== app);
    }

    SettingsGroup {
        SettingsSwitchRow {
            title: Translation.tr("Do not disturb")
            subtitle: page.dnd && Config.options.notifications.dndUntil > 0 ? Translation.tr("On until %1.").arg(DateTime.untilText(Config.options.notifications.dndUntil))
                : Translation.tr("Notifications are kept in the list but don't pop up.")
            checked: page.dnd
            onToggled: v => page.setDnd(v)
        }
        // Windows 11 "Turn on do not disturb automatically": a daily window, every day / weekdays / weekends
        CfgSwitch {
            title: Translation.tr("Turn on automatically")
            subtitle: Config.options.notifications.schedule.enable
                ? Translation.tr("On from %1 to %2. Turning it off by hand lasts until the next start.").arg(quietFrom.shown(Config.options.notifications.schedule.from)).arg(quietFrom.shown(Config.options.notifications.schedule.to))
                : Translation.tr("Do not disturb on a schedule, for example at night.")
            path: "notifications.schedule.enable"
        }
        SettingsRow {
            visible: Config.options.notifications.schedule.enable
            title: Translation.tr("From")
            TimeField {
                id: quietFrom
                value: Config.options.notifications.schedule.from
                onCommitted: v => Config.options.notifications.schedule.from = v
            }
            StyledText {
                text: Translation.tr("to")
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colSubtext
            }
            TimeField {
                value: Config.options.notifications.schedule.to
                onCommitted: v => Config.options.notifications.schedule.to = v
            }
        }
        CfgSegmented {
            visible: Config.options.notifications.schedule.enable
            title: Translation.tr("Repeat")
            path: "notifications.schedule.days"
            options: [{ label: Translation.tr("Every day"), value: "every" }, { label: Translation.tr("Weekdays"), value: "weekdays" },
                { label: Translation.tr("Weekends"), value: "weekends" }]
        }
        CfgSwitch {
            title: Translation.tr("Do not disturb in Focus mode")
            subtitle: Translation.tr("Focus mode (Super+F12) darkens everything but the window you work in.")
            path: "focusMode.dnd"
        }
        CfgSwitch { // KDE Plasma "Enable while screen sharing"
            title: Translation.tr("Hold messages while the screen is shared")
            subtitle: Translation.tr("In a call, others don't see them pop up. They wait in the list. Urgent ones still show.")
            path: "notifications.holdWhileSharing"
        }
        CfgSwitch { // the lock glance chip (count only)
            title: Translation.tr("Notifications on the lock screen")
            subtitle: Translation.tr("Show how many notifications are waiting.")
            path: "lock.widgets.notifications"
        }
        CfgSwitch { // lock.widgets.notificationContent had no switch (GNOME "Show details", macOS "Show previews: always / when unlocked")
            visible: Config.options.lock.widgets.notifications
            title: Translation.tr("Show details on the lock screen")
            subtitle: Translation.tr("Also show the app and title of the latest 3. Anyone at the screen can read them.")
            path: "lock.widgets.notificationContent"
        }
    }

    SettingsGroup {
        title: Translation.tr("Pop-ups")
        CfgSlider {
            title: Translation.tr("Show pop-ups for")
            subtitle: Translation.tr("Unless the app asks for a different time.")
            path: "notifications.timeout"
            factor: 0.001
            unit: " s"
            from: 1; to: 60; stepSize: 1; defaultValue: 7
        }
        CfgSwitch {
            visible: page.monitors.length > 1
            title: Translation.tr("Show on one display only")
            path: "notifications.monitor.enable"
        }
        CfgCombo {
            visible: page.monitors.length > 1 && Config.options.notifications.monitor.enable
            title: Translation.tr("Display")
            path: "notifications.monitor.name"
            options: page.monitors.map(m => ({ label: DisplayNames.name(m), value: m.name }))
        }
    }

    SettingsGroup {
        title: Translation.tr("App notifications")
        description: Translation.tr("Apps that have sent notifications. Turn off pop-ups for apps that interrupt too much.")
        SettingsRow {
            visible: page.apps.length === 0
            title: Translation.tr("No apps have sent notifications yet")
        }
        Repeater {
            model: page.apps
            delegate: SettingsSwitchRow {
                required property string modelData
                title: modelData
                subtitle: checked ? Translation.tr("Pop-ups on") : page.timed[modelData] ? Translation.tr("Pop-ups off until %1").arg(DateTime.untilText(page.timed[modelData]))
                    : Translation.tr("Pop-ups off, still shown in the list")
                checked: !page.muted.includes(modelData) && !page.timed[modelData]
                onToggled: v => page.setMuted(modelData, !v)
            }
        }
    }
}
