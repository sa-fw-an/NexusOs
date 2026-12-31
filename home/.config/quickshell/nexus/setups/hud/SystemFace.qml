// From caelestia-desktop-hud, modules/background/DesktopSystem.qml (GPL-3.0)
pragma ComponentBehavior: Bound
import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.motion
import qs.modules.ii.background.widgets.kit
import "."

Block {
    id: root
    heading: Translation.tr("System")
    property bool counted: false
    function count(): void {
        if (root.counted === root.live) return;
        root.counted = root.live;
        for (const kind of ["resources", "server", "net"]) HomeServerData.addUser(kind, root.live ? 1 : -1);
    }
    onLiveChanged: root.count()
    Component.onCompleted: root.count()
    Component.onDestruction: if (root.counted) for (const kind of ["resources", "server", "net"]) HomeServerData.addUser(kind, -1)
    readonly property real disk: HomeServerData.diskTotal > 0 ? HomeServerData.diskUsed / HomeServerData.diskTotal : -1

    Column {
        width: parent.width
        spacing: 11
        Level { label: Translation.tr("CPU"); value: ResourceUsage.cpuReady ? ResourceUsage.cpuUsage : -1; text: `${Math.round(value * 100)} %` }
        Level { label: Translation.tr("RAM"); value: ResourceUsage.ready ? ResourceUsage.memoryUsedPercentage : -1; text: `${(ResourceUsage.memoryUsed / 1048576).toFixed(1)} / ${(ResourceUsage.memoryTotal / 1048576).toFixed(0)} GB` }
        Level { label: Translation.tr("Disk"); value: root.disk; text: `${Math.round(value * 100)} %` }
        Level { label: Translation.tr("Temp."); value: HomeServerData.cpuTemp > 0 ? HomeServerData.cpuTemp / 100 : -1; text: `${Math.round(HomeServerData.cpuTemp)} °C` }
        Item {
            width: parent.width
            height: 20
            Small { anchors.bottom: parent.bottom; text: HomeServerData.netReady && HomeServerData.rateReady ? `↓ ${HomeServerData.formatRateShort(HomeServerData.rxRate)}` : "↓ --" }
            Small { anchors.bottom: parent.bottom; anchors.horizontalCenter: parent.horizontalCenter; text: HomeServerData.netReady && HomeServerData.rateReady ? `↑ ${HomeServerData.formatRateShort(HomeServerData.txRate)}` : "↑ --" }
            Small { anchors { bottom: parent.bottom; right: parent.right } text: Translation.tr("Up %1").arg(DateTime.uptime) }
        }
    }

    component Small: Words { font.pixelSize: Appearance.cardPx(13) }
    component Level: Item {
        id: level
        property string label: ""
        property string text: ""
        property real value: -1 // -1: not known yet
        width: parent.width
        height: 16
        Small { anchors.verticalCenter: parent.verticalCenter; width: Appearance.room(58); text: level.label }
        Rectangle {
            anchors { left: parent.left; leftMargin: Appearance.room(70); right: parent.right; rightMargin: Appearance.room(94); verticalCenter: parent.verticalCenter }
            height: 5
            radius: 2.5
            color: Qt.alpha(Appearance.m3colors.m3onSurface, 0.18)
            Rectangle {
                height: 5
                radius: 2.5
                width: Math.round(parent.width * Math.max(0, Math.min(1, level.value))) // whole pixels: memory is never twice the same, and each step is an animation
                color: Appearance.m3colors.m3primary
                Behavior on width { enabled: root.live; Anim { type: Anim.StandardLarge } }
            }
        }
        Words { anchors { right: parent.right; verticalCenter: parent.verticalCenter } text: level.value < 0 ? "--" : level.text; font.pixelSize: Appearance.cardPx(13) }
    }
}
