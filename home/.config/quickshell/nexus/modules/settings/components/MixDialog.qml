pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common

// A desktop of one's own from the parts of all setups. Every choice is on the screen at once; closing this leaves it there
// as "Your mix", until it is saved or thrown away.
SettingsDialog {
    id: root
    signal kept() // it needs a name
    width: 520
    title: Translation.tr("Mix your own setup")
    description: Translation.tr("Take each part from the setup you like best. You see it on the desktop at once.")

    Repeater {
        model: [
            { place: "bar", title: Translation.tr("Top bar") },
            { place: "dashboard", title: Translation.tr("Dashboard") },
            { place: "dock", title: Translation.tr("Dock") },
            { place: "desktop", title: Translation.tr("Desktop and widgets") },
            { place: "lock", title: Translation.tr("Lock screen") },
            { place: "style", title: Translation.tr("Shapes and style") }
        ]
        SettingsRow {
            id: row
            required property var modelData
            readonly property bool inBar: modelData.place === "dashboard" && Setups.framed
            title: modelData.title
            subtitle: row.inBar ? Translation.tr("This bar brings its own.") : ""
            enabled: !row.inBar
            SettingsComboBox {
                options: Setups.mixChoices(row.modelData.place).map(id => ({ label: Setups.nameOf(id), value: id }))
                current: row.inBar ? Setups.mix.bar : Setups.mix[row.modelData.place]
                onSelected: id => Setups.take(row.modelData.place, id)
                Accessible.name: row.modelData.title
            }
        }
    }
    buttons: [
        SettingsButton {
            label: Translation.tr("Go back")
            enabled: Setups.data.draft === true && !Setups.busy
            onClicked: { root.close(); Setups.dropDraft(); }
        },
        Item { Layout.fillWidth: true },
        SettingsButton {
            visible: Setups.data.draft === true && Setups.updates !== null
            label: Translation.tr("Update %1").arg(Setups.updates?.name ?? "")
            enabled: !Setups.busy
            onClicked: { root.close(); Setups.update(); }
        },
        SettingsButton {
            label: Translation.tr("Save…")
            suggested: true
            enabled: Setups.data.draft === true && !Setups.busy
            onClicked: root.kept()
        }
    ]
}
