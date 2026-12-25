import qs.modules.common
import qs.modules.common.widgets.states
import qs.services
import qs.services.core
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common.act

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
    Accessible.role: Accessible.Button
    Accessible.onPressAction: root.openMonitor()
    cursorShape: Qt.PointingHandCursor
    function openMonitor() { Act.shell(`command -v missioncenter >/dev/null && exec missioncenter; ${Config.options.apps.taskManager}`, Translation.tr("Couldn't open the task manager")); }
    onClicked: if (!Config.options.bar.tooltips.clickToShow) root.openMonitor() // there a click shows the details
    Accessible.name: [!root.hideCpu ? Translation.tr("Processor %1").arg(ResourceUsage.cpuText) : "",
        !root.hideMemory ? Translation.tr("Memory %1").arg(ResourceUsage.memoryText) : ""].filter(s => s).join(", ")
    // hover / press layer like the rest of the bar (caelestia StateLayer); passive hover
    HoverHandler { id: stateHover }
    HoverLayer {
        anchors.topMargin: 4; anchors.bottomMargin: 4
        radius: Appearance.rounding.small
        hovered: stateHover.hovered
        pressed: root.pressed
    }
    ServiceRef { service: ResourceUsage; active: root.visible } // poll only while shown (also covers the popup)

    RowLayout {
        id: rowLayout

        spacing: 0
        anchors.fill: parent
        anchors.leftMargin: Appearance.spacing.xs
        anchors.rightMargin: Appearance.spacing.xs

        Resource {
            id: cpu
            iconName: "memory"
            visible: !root.hideCpu
            percentage: ResourceUsage.cpuUsage
            known: ResourceUsage.cpuReady
            shown: Config.options.bar.resources.alwaysShowCpu || 
                !(MprisController.activePlayer?.trackTitle?.length > 0) ||
                root.alwaysShowAllResources
            warningThreshold: Config.options.bar.resources.cpuWarningThreshold
        }

        Resource {
            iconName: "memory_alt"
            visible: !root.hideMemory
            Layout.leftMargin: cpu.visible && cpu.shown ? 6 : 0
            percentage: ResourceUsage.memoryUsedPercentage
            known: ResourceUsage.ready
            warningThreshold: Config.options.bar.resources.memoryWarningThreshold
        }

        Resource {
            iconName: "swap_horiz"
            visible: !root.hideMemory
            percentage: ResourceUsage.swapUsedPercentage
            known: ResourceUsage.ready
            // an empty or missing swap is noise ("0" next to RAM whenever no media plays); the
            // swap gauge appears once swap is in use (GNOME System Monitor / macOS iStat show swap only when used)
            // It is in the popup at any level; in the bar only while high (in at 60 %, out under 50 %, so it does not blink)
            property bool high: false
            readonly property real level: known ? percentage : -1
            onLevelChanged: if (level >= 0.6) high = true; else if (level >= 0 && level < 0.5) high = false
            shown: known && ResourceUsage.swapTotal > 0 && percentage >= 0.01 && (high || Config.options.bar.resources.alwaysShowSwap || root.alwaysShowAllResources)
            Layout.leftMargin: shown ? 6 : 0
            warningThreshold: Config.options.bar.resources.swapWarningThreshold
        }

    }

    ResourcesPopup {
        hoverTarget: root
    }
}
