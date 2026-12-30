// The double gauges are from caelestia-dots/shell, modules/dashboard/Performance.qml (GPL-3.0).
pragma ComponentBehavior: Bound
import qs.services
import qs.services.core
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.background.widgets.kit
import QtQuick
import Quickshell.Io
import "."

Item {
    id: root
    implicitWidth: Appearance.room(835)
    implicitHeight: Appearance.room(278)
    ServiceRef { service: ResourceUsage; active: root.visible }
    property bool counted: false
    function count(): void {
        if (root.counted === root.visible) return;
        root.counted = root.visible;
        HomeServerData.addUser("server", root.visible ? 1 : -1);
    }
    onVisibleChanged: root.count()
    Component.onCompleted: root.count()
    Component.onDestruction: if (root.counted) HomeServerData.addUser("server", -1)
    property int cores: 0
    FileView { path: "/proc/cpuinfo"; printErrors: false; onLoaded: root.cores = (text().match(/^processor/gm) ?? []).length }
    function gb(kb: real): string { return `${(kb / 1048576).toFixed(1)} GB`; }
    readonly property bool swap: ResourceUsage.ready && ResourceUsage.swapTotal > 1

    Row {
        anchors.centerIn: parent
        spacing: Appearance.room(56)
        Gauge {
            anchors.verticalCenter: parent.verticalCenter
            value1: root.swap ? ResourceUsage.swapUsedPercentage : 0
            value2: HomeServerData.load1 >= 0 ? Math.min(1, HomeServerData.load1 / Math.max(1, root.cores)) : 0
            text1: root.swap ? root.gb(ResourceUsage.swapUsed) : "--"
            label1: Translation.tr("Swap")
            text2: HomeServerData.load1 >= 0 ? HomeServerData.load1.toFixed(1) : "--"
            label2: Translation.tr("Load")
        }
        Gauge {
            primary: true
            value1: HomeServerData.cpuTemp / 100
            value2: ResourceUsage.cpuReady ? ResourceUsage.cpuUsage : 0
            text1: HomeServerData.cpuTemp > 0 ? `${Math.round(HomeServerData.cpuTemp)}°C` : "--"
            label1: Translation.tr("CPU temp")
            text2: ResourceUsage.cpuText
            label2: Translation.tr("Usage")
        }
        Gauge {
            anchors.verticalCenter: parent.verticalCenter
            value1: ResourceUsage.ready ? ResourceUsage.memoryUsedPercentage : 0
            value2: HomeServerData.diskTotal > 0 ? HomeServerData.diskUsed / HomeServerData.diskTotal : 0
            text1: ResourceUsage.ready ? root.gb(ResourceUsage.memoryUsed) : "--"
            label1: Translation.tr("Memory")
            text2: HomeServerData.diskTotal > 0 ? `${Math.round(HomeServerData.diskUsed / 1073741824)} GB` : "--"
            label2: Translation.tr("Storage")
        }
    }

    // two values on one ring: the large one along the bottom, the small one along the top, both from the right-hand gap
    component Gauge: Item {
        id: gauge
        property bool primary: false
        property real value1
        property real value2
        property string text1
        property string text2
        property string label1
        property string label2
        readonly property real unit: (primary ? 1.2 : 1) * Appearance.textRoom
        width: 200 * unit
        height: width
        Arc { anchors.fill: parent; stroke: 10 * gauge.unit; from: 45; sweep: 170; value: gauge.value1 }
        Arc { anchors.fill: parent; stroke: 10 * gauge.unit; from: 230; sweep: 130; value: gauge.value2; color: Appearance.m3colors.m3secondary }
        Column {
            anchors.centerIn: parent
            spacing: Appearance.room(4)
            StyledText { anchors.horizontalCenter: parent.horizontalCenter; text: gauge.text1; font.pixelSize: 34 * gauge.unit; color: Appearance.m3colors.m3onSurface }
            StyledText { anchors.horizontalCenter: parent.horizontalCenter; text: gauge.label1; font.pixelSize: 15 * gauge.unit; color: Appearance.m3colors.m3onSurfaceVariant }
        }
        Column {
            x: parent.width - width / 2 - 4
            y: parent.height * 0.57
            StyledText { anchors.horizontalCenter: parent.horizontalCenter; text: gauge.text2; font.pixelSize: 15 * gauge.unit; color: Appearance.m3colors.m3onSurface }
            StyledText { anchors.horizontalCenter: parent.horizontalCenter; text: gauge.label2; font.pixelSize: 13 * gauge.unit; color: Appearance.m3colors.m3onSurfaceVariant }
        }
    }
}
