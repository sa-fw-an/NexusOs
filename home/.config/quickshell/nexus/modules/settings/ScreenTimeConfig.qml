pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.components
import qs.modules.settings.components.time
import qs.modules.settings.screenTime

SettingsPage {
    id: page
    title: Translation.tr("Screen time")

    property string mode: "day"
    property string day: ""  // "" = today, also when midnight passes
    property int hour: -1    // only the apps of this hour
    property bool all: false // the whole list, not only the first few
    readonly property int few: 6
    readonly property var usage: ScreenTime.report(page.mode, page.day)
    readonly property var apps: page.hour >= 0 && page.mode === "day" ? ScreenTime.report("day", page.day, page.hour).apps : page.usage.apps
    readonly property bool something: ScreenTime.enabled || ScreenTime.first !== ""

    Component.onCompleted: ScreenTime.refresh()
    onLookedAgain: ScreenTime.refresh()

    function go(mode, day) {
        page.mode = mode;
        page.day = day >= ScreenTime.today ? "" : day;
        page.hour = -1;
        page.all = false;
    }

    SettingsGroup {
        CfgSwitch {
            title: Translation.tr("Count screen time")
            subtitle: Translation.tr("How long each app is in front of you. Only the names of apps and their times are kept, and they never leave this computer.")
            path: "screenTime.enable"
        }
    }

    SettingsGroup {
        visible: page.something
        UsageCard {
            usage: page.usage
            hour: page.hour
            onMove: by => page.go(page.mode, ScreenTime.moved(page.mode, page.day || ScreenTime.today, by))
            onMode: name => page.go(name, page.day)
            onPick: i => {
                if (page.mode === "day") page.hour = page.hour === i ? -1 : i;
                else if (page.usage.days[i] <= ScreenTime.today) page.go("day", page.usage.days[i]);
            }
        }
    }

    SettingsGroup {
        visible: page.something && (page.apps.length > 0 || page.hour >= 0)
        title: page.hour < 0 ? Translation.tr("Apps") : Translation.tr("Apps from %1 to %2").arg(ScreenTime.hourText(page.hour)).arg(ScreenTime.hourText(page.hour + 1))
        SettingsRow {
            visible: page.apps.length === 0
            title: Translation.tr("No apps in this hour")
        }
        Repeater {
            model: ScriptModel {
                values: (page.all ? page.apps : page.apps.slice(0, page.few)).map(a => a.app)
            }
            UsageRow {
                required property string modelData
                app: modelData
                seconds: page.apps.find(a => a.app === modelData)?.seconds ?? 0
                most: page.apps[0]?.seconds ?? 0
                onOpenChanged: page.heldRow = null // it grows downwards: its first line stays where it is
                onExclude: confirmExclude.ask(app)
            }
        }
        SettingsRow {
            visible: !page.all && page.apps.length > page.few
            title: Translation.tr("Show all %1 apps").arg(page.apps.length)
            clickable: true
            minHeight: 44
            onClicked: page.all = true
        }
    }

    SettingsGroup {
        visible: ScreenTime.limits.length > 0
        title: Translation.tr("Daily limits")
        description: Translation.tr("A notification tells you once a day. The app stays open.")
        Repeater {
            model: ScreenTime.limits.map(l => l.app)
            SettingsRow {
                id: limitRow
                required property string modelData
                title: ScreenTime.nameOf(modelData)
                LimitBox { app: limitRow.modelData }
            }
        }
    }

    SettingsGroup {
        visible: ScreenTime.excluded.length > 0
        title: Translation.tr("Not counted")
        Repeater {
            model: ScreenTime.excluded
            SettingsRow {
                id: excludedRow
                required property string modelData
                title: ScreenTime.nameOf(modelData)
                SettingsButton {
                    label: Translation.tr("Count again")
                    onClicked: ScreenTime.include(excludedRow.modelData)
                }
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("Breaks")
        description: Translation.tr("A few seconds without the keyboard and the mouse count as a break, so nothing disturbs you when you have just had one.")
        CfgSwitch {
            title: Translation.tr("Rest your eyes")
            subtitle: Translation.tr("Every 20 minutes, look away from the screen for 20 seconds.")
            path: "breaks.eyes"
        }
        CfgSwitch {
            title: Translation.tr("Move")
            subtitle: Translation.tr("Get up now and then.")
            path: "breaks.move"
        }
        CfgCombo {
            visible: Config.options.breaks.move
            title: Translation.tr("Move every")
            path: "breaks.moveEvery"
            options: [20, 30, 45, 60, 90].map(n => ({ label: Translation.tr("%1 min").arg(n), value: n }))
        }
        CfgCombo {
            visible: Config.options.breaks.move
            title: Translation.tr("For")
            path: "breaks.moveLength"
            options: [2, 3, 5, 10, 15].map(n => ({ label: Translation.tr("%1 min").arg(n), value: n }))
        }
        CfgSwitch {
            visible: Config.options.breaks.eyes || Config.options.breaks.move
            title: Translation.tr("Play a sound when a break is over")
            path: "breaks.sound"
        }
    }

    SettingsGroup {
        title: Translation.tr("Bedtime")
        CfgSwitch {
            title: Translation.tr("Remind me to go to bed")
            path: "breaks.bed"
        }
        SettingsRow {
            visible: Config.options.breaks.bed
            title: Translation.tr("At")
            TimeField {
                value: Config.options.breaks.bedTime
                onCommitted: v => Config.options.breaks.bedTime = v
            }
        }
    }

    SettingsGroup {
        visible: page.something
        title: Translation.tr("What is kept")
        CfgCombo {
            title: Translation.tr("Keep screen time for")
            subtitle: Translation.tr("Older days are deleted by themselves.")
            path: "screenTime.keepDays"
            options: [{ label: Translation.tr("30 days"), value: 30 }, { label: Translation.tr("90 days"), value: 90 }, { label: Translation.tr("6 months"), value: 183 }, { label: Translation.tr("1 year"), value: 365 }]
        }
        SettingsRow {
            title: Translation.tr("Delete screen time")
            subtitle: Translation.tr("Limits and apps that are not counted stay.")
            SettingsButton {
                label: Translation.tr("Delete all…")
                destructive: true
                enabled: ScreenTime.first !== ""
                onClicked: confirmDelete.open()
            }
        }
    }

    SettingsDialog {
        id: confirmDelete
        title: Translation.tr("Delete all screen time?")
        description: Translation.tr("The times of all days are deleted for good.")
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Cancel"); onClicked: confirmDelete.close() },
            SettingsButton {
                label: Translation.tr("Delete all")
                destructive: true
                onClicked: { ScreenTime.deleteAll(); page.go(page.mode, ""); confirmDelete.close(); }
            }
        ]
    }
    SettingsDialog {
        id: confirmExclude
        property string app: ""
        function ask(app) { confirmExclude.app = app; confirmExclude.open(); }
        title: Translation.tr("Stop counting %1?").arg(ScreenTime.nameOf(confirmExclude.app))
        description: Translation.tr("Its times so far are deleted. You can count it again later.")
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Cancel"); onClicked: confirmExclude.close() },
            SettingsButton {
                label: Translation.tr("Stop counting")
                destructive: true
                onClicked: { ScreenTime.exclude(confirmExclude.app); confirmExclude.close(); }
            }
        ]
    }
}
