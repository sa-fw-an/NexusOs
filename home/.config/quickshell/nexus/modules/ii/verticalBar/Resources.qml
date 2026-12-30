import qs.services
import qs.services.core
import qs.modules.common
import QtQuick
import QtQuick.Layouts
import qs.modules.ii.bar as Bar

MouseArea {
    id: root
    property bool alwaysShowAllResources: false
    implicitHeight: columnLayout.implicitHeight
    implicitWidth: columnLayout.implicitWidth
    Accessible.role: Accessible.StaticText
    Accessible.name: [Translation.tr("Processor %1").arg(ResourceUsage.cpuText), Translation.tr("Memory %1").arg(ResourceUsage.memoryText)].join(", ")
    hoverEnabled: !Config.options.bar.tooltips.clickToShow
    ServiceRef { service: ResourceUsage; active: root.visible } // poll only while shown

    ColumnLayout {
        id: columnLayout
        spacing: Appearance.spacing.s
        anchors.fill: parent

        Resource {
            Layout.alignment: Qt.AlignHCenter
            iconName: "memory"
            percentage: ResourceUsage.cpuUsage
            known: ResourceUsage.cpuReady
            warningThreshold: Config.options.bar.resources.cpuWarningThreshold
        }

        Resource {
            Layout.alignment: Qt.AlignHCenter
            iconName: "memory_alt"
            percentage: ResourceUsage.memoryUsedPercentage
            known: ResourceUsage.ready
            warningThreshold: Config.options.bar.resources.memoryWarningThreshold
        }

        Resource {
            Layout.alignment: Qt.AlignHCenter
            iconName: "swap_horiz"
            percentage: ResourceUsage.swapUsedPercentage
            known: ResourceUsage.ready
            warningThreshold: Config.options.bar.resources.swapWarningThreshold
        }

    }

    Bar.ResourcesPopup {
        hoverTarget: root
    }
}
