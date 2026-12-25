import QtQuick
import Quickshell
import qs
import qs.services
import qs.modules.common.act

QuickToggleModel {
    name: Translation.tr("Colour picker")
    hasStatusText: false
    toggled: false
    icon: "colorize"

    mainAction: () => {
        GlobalStates.sidebarRightOpen = false;
        delayedActionTimer.start();
    }
    Timer {
        id: delayedActionTimer
        interval: 300
        repeat: false
        onTriggered: {
            Act.launch(["hyprpicker", "-a"], Translation.tr("Couldn't start the colour picker"));
        }
    }

    tooltipText: Translation.tr("Colour picker")
}
