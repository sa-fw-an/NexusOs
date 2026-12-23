import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts

StyledPopup {
    id: root

    // Helper function to format KB to GB
    function formatKB(kb) {
        if (!ResourceUsage.ready) return "--";
        return (kb / (1024 * 1024)).toFixed(1) + " GB";
    }

    Row {
        anchors.centerIn: parent
        spacing: Appearance.spacing.m

        Column {
            anchors.top: parent.top
            spacing: Appearance.spacing.s

            StyledPopupHeaderRow {
                icon: "memory"
                label: Translation.tr("Memory")
            }
            Column {
                spacing: Appearance.spacing.xs
                StyledPopupValueRow {
                    icon: "clock_loader_60"
                    label: Translation.tr("Used")
                    value: root.formatKB(ResourceUsage.memoryUsed)
                }
                StyledPopupValueRow {
                    icon: "check_circle"
                    label: Translation.tr("Available")
                    value: root.formatKB(ResourceUsage.memoryFree)
                }
                StyledPopupValueRow {
                    icon: "empty_dashboard"
                    label: Translation.tr("Total")
                    value: root.formatKB(ResourceUsage.memoryTotal)
                }
            }
        }

        Column {
            visible: ResourceUsage.swapTotal > 0
            anchors.top: parent.top
            spacing: Appearance.spacing.s

            StyledPopupHeaderRow {
                icon: "swap_horiz"
                label: Translation.tr("Swap")
            }
            Column {
                spacing: Appearance.spacing.xs
                StyledPopupValueRow {
                    icon: "clock_loader_60"
                    label: Translation.tr("Used")
                    value: root.formatKB(ResourceUsage.swapUsed)
                }
                StyledPopupValueRow {
                    icon: "check_circle"
                    label: Translation.tr("Free")
                    value: root.formatKB(ResourceUsage.swapFree)
                }
                StyledPopupValueRow {
                    icon: "empty_dashboard"
                    label: Translation.tr("Total")
                    value: root.formatKB(ResourceUsage.swapTotal)
                }
            }
        }

        Column {
            anchors.top: parent.top
            spacing: Appearance.spacing.s

            StyledPopupHeaderRow {
                icon: "planner_review"
                label: Translation.tr("Processor")
            }
            Column {
                spacing: Appearance.spacing.xs
                StyledPopupValueRow {
                    icon: "bolt"
                    label: Translation.tr("Usage")
                    value: ResourceUsage.cpuText
                }
            }
        }
    }
}
