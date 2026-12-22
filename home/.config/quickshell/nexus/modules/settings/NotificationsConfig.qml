pragma ComponentBehavior: Bound
import QtQuick
import qs.modules.common.naming
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.components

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
    readonly property var apps: [...new Set([...page.historyApps, ...page.muted])].filter(a => a && a.length > 0).sort((a, b) => a.localeCompare(b))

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
        running: !page.inShell && page.visible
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
                page.historyApps = [...new Set(JSON.parse(text()).map(n => n.appName))];
            } catch (e) {}
        }
    }
    Process {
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
    }

    SettingsGroup {
        SettingsSwitchRow {
            title: Translation.tr("Do Not Disturb")
            subtitle: Translation.tr("Notifications are kept in the list but don't pop up.")
            checked: page.dnd
            onToggled: v => page.setDnd(v)
        }
        // gap-notif-quiet (Windows 11 "Turn on do not disturb automatically"): a daily window, every day / weekdays / weekends
        CfgSwitch {
            title: Translation.tr("Turn on automatically")
            subtitle: Config.options.notifications.schedule.enable
                ? Translation.tr("On from %1 to %2. Turning it off by hand lasts until the next start.").arg(Config.options.notifications.schedule.from).arg(Config.options.notifications.schedule.to)
                : Translation.tr("Do Not Disturb on a schedule, for example at night.")
            path: "notifications.schedule.enable"
        }
        SettingsRow {
            visible: Config.options.notifications.schedule.enable
            title: Translation.tr("From")
            QuietTimeField {
                value: Config.options.notifications.schedule.from
                onCommitted: v => Config.options.notifications.schedule.from = v
            }
            StyledText {
                text: Translation.tr("to")
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colSubtext
            }
            QuietTimeField {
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
        CfgSwitch { // the lock glance chip (count only); was a disabled "not available" row that contradicted it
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
                subtitle: checked ? Translation.tr("Pop-ups on") : Translation.tr("Pop-ups off, still shown in the list")
                checked: !page.muted.includes(modelData)
                onToggled: v => page.setMuted(modelData, !v)
            }
        }
    }

    component QuietTimeField: SettingsTextField { // same as DisplaysConfig's night-light TimeField
        id: tf
        property string value
        signal committed(string v)
        implicitWidth: 92
        text: value
        horizontalAlignment: Text.AlignHCenter
        inputMask: "99:99"
        wrapMode: TextEdit.NoWrap
        onEditingFinished: {
            const m = text.match(/^(\d{2}):(\d{2})$/);
            if (m && Number(m[1]) < 24 && Number(m[2]) < 60) tf.committed(text);
            else text = value;
        }
    }
}
