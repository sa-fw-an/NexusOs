import QtQuick
import qs.services
import qs.modules.common

QuickToggleModel {
    name: Translation.tr("Dark mode")
    statusText: Appearance.m3colors.darkmode ? Translation.tr("Dark") : Translation.tr("Light")

    toggled: Appearance.m3colors.darkmode
    icon: "contrast"
    
    mainAction: () => {
        MaterialThemeLoader.toggleLightDark();
    }

    tooltipText: Translation.tr("Dark mode")
}
