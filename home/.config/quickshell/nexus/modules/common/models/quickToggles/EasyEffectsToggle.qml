import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.common.act

QuickToggleModel {
    name: Translation.tr("EasyEffects")

    available: EasyEffects.available
    toggled: EasyEffects.active
    icon: "graphic_eq"

    Component.onCompleted: {
        EasyEffects.fetchActiveState()
    }

    mainAction: () => {
        EasyEffects.toggle()
    }

    altAction: () => {
        Act.launch(["bash", "-c", "command -v easyeffects >/dev/null && exec easyeffects; exec flatpak run com.github.wwmm.easyeffects"], Translation.tr("Couldn't open EasyEffects")) // not `a || b`, see EasyEffects.qml
        GlobalStates.sidebarRightOpen = false
    }

    tooltipText: Translation.tr("EasyEffects | Right-click to configure")
}
