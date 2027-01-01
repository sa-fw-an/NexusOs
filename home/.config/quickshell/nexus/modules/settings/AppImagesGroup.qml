pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.request
import qs.modules.settings.components

// Settings > Apps: the programs in one file (AppImages) that were added to the apps. nexus-open asks before it changes one
SettingsGroup {
    id: root
    readonly property string opener: Quickshell.env("HOME") + "/.local/bin/nexus-open"
    property var apps: []
    property bool checked: false
    readonly property bool looking: list.busy && list.command.length > 2
    function look(): void { if (!root.looking) list.ask([root.opener, "apps"]); }

    visible: root.apps.length > 0
    title: Translation.tr("Programs in one file")
    description: Translation.tr("AppImages that you added to your apps.")
    headerSuffix: SettingsButton {
        label: root.looking ? Translation.tr("Checking…") : Translation.tr("Check for newer ones")
        enabled: !root.looking
        onClicked: list.ask([root.opener, "apps", "check"])
    }
    Component.onCompleted: root.look()

    Request {
        id: list
        onAnswered: text => {
            let got;
            try { got = JSON.parse(text); } catch (e) { return; }
            if (list.command.length > 2) root.checked = true;
            else for (const a of got) a.newer = root.apps.find(o => o.id === a.id && o.version === a.version)?.newer; // what the last check found
            root.apps = got;
        }
    }
    Repeater {
        model: root.apps
        delegate: SettingsRow {
            id: row
            required property var modelData
            icon: "deployed_code"
            title: row.modelData.name
            subtitle: [row.modelData.version ? Translation.tr("Version %1").arg(row.modelData.version) : "", row.modelData.size,
                row.modelData.newer ? Translation.tr("%1 is there").arg(row.modelData.newer) : row.modelData.silent ? Translation.tr("GitHub did not answer")
                : root.checked && !row.modelData.source ? Translation.tr("Newer versions: look on its website") : root.checked ? Translation.tr("No newer one found") : ""].filter(s => s).join(" · ")
            SettingsButton {
                visible: !!row.modelData.newer
                suggested: true
                label: Translation.tr("Update…")
                onClicked: Quickshell.execDetached([root.opener, "app", "update", row.modelData.id])
            }
            SettingsButton {
                label: Translation.tr("Remove…")
                onClicked: Quickshell.execDetached([root.opener, "app", "remove", row.modelData.id])
            }
        }
    }
}
