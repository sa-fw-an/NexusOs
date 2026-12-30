import QtQuick
import Quickshell.Services.UPower
import qs.services

QuickToggleModel {
    name: Translation.tr("Power profile")
    available: Battery.profilesKnown // without the service a click did nothing
    Component.onCompleted: Battery.checkProfiles()
    toggled: Battery.profilesKnown && PowerProfiles.profile !== PowerProfile.Balanced
    icon: switch(PowerProfiles.profile) {
        case PowerProfile.PowerSaver: return "energy_savings_leaf"
        case PowerProfile.Balanced: return "airwave"
        case PowerProfile.Performance: return "local_fire_department"
    }
    statusText: !Battery.profilesKnown ? Translation.tr("Not available") : PowerProfiles.profile === PowerProfile.PowerSaver ? Translation.tr("Power saver")
        : PowerProfiles.profile === PowerProfile.Performance ? Translation.tr("Performance") : Translation.tr("Balanced")
    
    mainAction: () => {
        if (PowerProfiles.hasPerformanceProfile) {
            switch(PowerProfiles.profile) {
                case PowerProfile.PowerSaver: PowerProfiles.profile = PowerProfile.Balanced
                break;
                case PowerProfile.Balanced: PowerProfiles.profile = PowerProfile.Performance
                break;
                case PowerProfile.Performance: PowerProfiles.profile = PowerProfile.PowerSaver
                break;
            }
        } else {
            PowerProfiles.profile = PowerProfiles.profile == PowerProfile.Balanced ? PowerProfile.PowerSaver : PowerProfile.Balanced
        }
    }
    tooltipText: Translation.tr("Click to cycle through power profiles")
}
