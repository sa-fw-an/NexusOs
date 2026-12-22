import QtQuick
import qs
import qs.services

// "Project" quick toggle: shows the display mode, opens the SUPER+P panel (services/DisplayMode.qml)
QuickToggleModel {
    name: Translation.tr("Project")
    statusText: DisplayMode.hasExternal ? (DisplayMode.modeLabel(DisplayMode.current) || Translation.tr("Displays"))
        : Translation.tr("No second screen")
    toggled: DisplayMode.hasExternal && DisplayMode.current !== "internal" && DisplayMode.current !== ""
    icon: "screen_share"

    mainAction: () => {
        GlobalStates.sidebarRightOpen = false;
        openTimer.start();
    }
    Timer {
        id: openTimer
        interval: 220 // after the sidebar has closed
        onTriggered: DisplayMode.openPanel()
    }

    tooltipText: Translation.tr("Project: laptop screen only, duplicate, extend or second screen only (Super+P)")
}
