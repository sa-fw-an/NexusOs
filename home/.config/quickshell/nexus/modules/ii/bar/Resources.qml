import qs.modules.common
import qs.modules.common.widgets.states
import qs.services
import qs.services.core
import QtQuick
import QtQuick.Layouts

MouseArea {
    id: root
    property bool borderless: Config.options.bar.borderless
    property bool alwaysShowAllResources: false
    // hidden one by one when a visible desktop widget already shows that value
    property bool hideMemory: false
    property bool hideCpu: false
    readonly property bool anyShown: !root.hideMemory || !root.hideCpu
    implicitWidth: rowLayout.implicitWidth + rowLayout.anchors.leftMargin + rowLayout.anchors.rightMargin
    implicitHeight: Appearance.sizes.barHeight
    hoverEnabled: !Config.options.bar.tooltips.clickToShow
    // named for AT-SPI / Orca (the bar exposed only unnamed frames; GNOME Shell panel buttons name themselves)
    Accessible.role: Accessible.StaticText
    Accessible.name: [!root.hideCpu ? Translation.tr("Processor %1%").arg(Math.round(ResourceUsage.cpuUsage * 100)) : "",
        !root.hideMemory ? Translation.tr("Memory %1%").arg(Math.round(ResourceUsage.memoryUsedPercentage * 100)) : ""].filter(s => s).join(", ")
    // hover / press layer like the rest of the bar (caelestia StateLayer); passive hover
    HoverHandler { id: stateHover }
    HoverLayer {
        anchors.topMargin: 4; anchors.bottomMargin: 4
        radius: Appearance.rounding.small
        hovered: stateHover.hovered
        pressed: root.pressed
    }
    ServiceRef { service: ResourceUsage; active: root.visible } // NexusOS: poll only while shown (also covers the popup)

    RowLayout {
        id: rowLayout

        spacing: 0
        anchors.fill: parent
        anchors.leftMargin: Appearance.spacing.xs
        anchors.rightMargin: Appearance.spacing.xs

        Resource {
            iconName: "memory"
            visible: !root.hideMemory
            percentage: ResourceUsage.memoryUsedPercentage
            warningThreshold: Config.options.bar.resources.memoryWarningThreshold
        }

        Resource {
            iconName: "swap_horiz"
            visible: !root.hideMemory
            percentage: ResourceUsage.swapUsedPercentage
            // an empty or missing swap is noise ("0" next to RAM whenever no media plays); the
            // swap gauge appears once swap is in use (GNOME System Monitor / macOS iStat show swap only when used)
            shown: ResourceUsage.swapTotal > 0 && percentage >= 0.01 && (Config.options.bar.resources.alwaysShowSwap ||
                (MprisController.activePlayer?.trackTitle == null) ||
                root.alwaysShowAllResources)
            Layout.leftMargin: shown ? 6 : 0
            warningThreshold: Config.options.bar.resources.swapWarningThreshold
        }

        Resource {
            iconName: "planner_review"
            visible: !root.hideCpu
            percentage: ResourceUsage.cpuUsage
            shown: Config.options.bar.resources.alwaysShowCpu || 
                !(MprisController.activePlayer?.trackTitle?.length > 0) ||
                root.alwaysShowAllResources
            Layout.leftMargin: shown ? 6 : 0
            warningThreshold: Config.options.bar.resources.cpuWarningThreshold
        }

    }

    ResourcesPopup {
        hoverTarget: root
    }
}
