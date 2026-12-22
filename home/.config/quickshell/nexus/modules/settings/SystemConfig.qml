import QtQuick
import qs.services
import qs.modules.common.widgets
import qs.modules.settings.components

SettingsPage {
    id: page
    title: Translation.tr("System")

    component NavRow: SettingsRow {
        property string target
        clickable: true
        showChevron: true
        onClicked: HyprSettings.navigateTo(target)
    }

    SettingsGroup {
        NavRow { title: Translation.tr("Region & language"); subtitle: Translation.tr("Language and formats"); target: "Region & Language" }
        NavRow { title: Translation.tr("Date & time"); subtitle: Translation.tr("Time zone, clock format and automatic time"); target: "Date & Time" }
        NavRow { title: Translation.tr("Users"); subtitle: Translation.tr("Your account, picture and password"); target: "Users" }
        NavRow { title: Translation.tr("Sharing"); subtitle: Translation.tr("Device name and remote login"); target: "Sharing" }
        NavRow { title: Translation.tr("About"); subtitle: Translation.tr("Device and software information"); target: "About" }
    }
    SettingsGroup {
        NavRow { title: Translation.tr("Advanced"); subtitle: Translation.tr("AI, cheat sheet, services and the configuration file"); target: "Advanced" }
    }
}
