import qs.modules.common
import qs.modules.common.models.quickToggles
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts

import qs.modules.ii.sidebarRight.quickToggles.classicStyle

AbstractQuickPanel {
    id: root
    Layout.alignment: Qt.AlignHCenter
    implicitWidth: buttonGroup.implicitWidth
    implicitHeight: buttonGroup.implicitHeight
    color: "transparent"

    ButtonGroup {
        id: buttonGroup
        spacing: Appearance.spacing.xs
        padding: Appearance.spacing.xs
        color: Appearance.colors.colLayer1

        ClassicToggle {
            model: NetworkToggle {}
            buttonIcon: Network.offAsked ? "warning" : model.icon
            altAction: () => root.openWifiDialog()
        }
        ClassicToggle {
            model: BluetoothToggle {}
            altAction: () => root.openBluetoothDialog()
        }
        ClassicToggle {
            model: NightLightToggle { tooltipText: Translation.tr("Night Light | Right-click to toggle Auto mode") }
            altAction: () => Config.options.light.night.automatic = !Config.options.light.night.automatic
        }
        ClassicToggle { model: GameModeToggle {} }
        ClassicToggle { model: IdleInhibitorToggle {} }
        ClassicToggle {
            model: EasyEffectsToggle {}
            buttonIcon: "instant_mix"
        }
        ClassicToggle {
            model: CloudflareWarpToggle {}
            buttonIcon: ""
            logo: "cloudflare-dns-symbolic"
        }
    }
}
