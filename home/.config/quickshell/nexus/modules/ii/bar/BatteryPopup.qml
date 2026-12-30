import qs.modules.common
import qs.services
import QtQuick
import QtQuick.Layouts

StyledPopup {
    id: root
    
    ColumnLayout {
        id: columnLayout
        anchors.centerIn: parent
        spacing: Appearance.spacing.xs

        // Header
        StyledPopupHeaderRow {
            icon: "battery_android_full"
            label: Translation.tr("Battery")
        }

        // GNOME power menu / macOS battery menu: the level and the power source come first; a plugged-in, held
        // battery is not "Discharging"
        StyledPopupValueRow {
            icon: Battery.onAc ? "power" : "battery_android_full"
            label: Battery.chargeState == 4 ? Translation.tr("Fully charged")
                : Battery.isCharging ? Translation.tr("Charging")
                : Battery.onAc ? Translation.tr("Plugged in, not charging")
                : Translation.tr("On battery")
            value: `${Math.round(Battery.percentage * 100)}%`
        }

        StyledPopupValueRow {
            visible: {
                let timeValue = Battery.isCharging ? Battery.timeToFull : Battery.timeToEmpty;
                let power = Battery.energyRate;
                // on the charger a held battery reports a few hundredths of a watt, which made "1385 h"
                return (Battery.isCharging || !Battery.onAc) && !(Battery.chargeState == 4 || timeValue <= 0 || power <= 0.01);
            }
            icon: "schedule"
            label: Battery.isCharging ? Translation.tr("Time to full") : Translation.tr("Time to empty")
            value: DateTime.lengthText(Battery.isCharging ? Battery.timeToFull : Battery.timeToEmpty)
        }

        StyledPopupValueRow {
            visible: (Battery.isCharging || !Battery.onAc) && Battery.chargeState != 4 && Battery.energyRate > 0.01
            icon: "bolt"
            label: Battery.isCharging ? Translation.tr("Charge rate") : Translation.tr("Power draw")
            value: `${Battery.energyRate.toFixed(1)} W`
        }

        StyledPopupValueRow {
            visible: Battery.health > 0.5 // 0 = the battery does not report it (no "0.0%")
            icon: "heart_check"
            label: Translation.tr("Health")
            value: `${Math.round(Battery.health)}%`
        }
    }
}
