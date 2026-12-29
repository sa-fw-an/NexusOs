// From caelestia-dots/shell, modules/bar/popouts/Battery.qml (GPL-3.0).
pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import QtQuick
import Quickshell.Services.UPower

Column {
    id: root
    width: Appearance.room(250)
    spacing: 12
    StyledText {
        text: Battery.available ? Translation.tr("Remaining: %1%").arg(Math.round(Battery.percentage * 100)) : Translation.tr("No battery")
        font.pixelSize: Appearance.px(16)
        font.weight: Font.Medium
        color: Appearance.m3colors.m3onSurface
    }
    StyledText {
        width: parent.width
        visible: Battery.available
        wrapMode: Text.WordWrap
        font.pixelSize: Appearance.px(14)
        color: Appearance.m3colors.m3onSurfaceVariant
        text: {
            const left = Battery.isCharging ? Battery.timeToFull : Battery.onAc ? 0 : Battery.timeToEmpty;
            if (left > 0) return (Battery.isCharging ? Translation.tr("Full in %1") : Translation.tr("Lasts another %1")).arg(DateTime.formatDuration(left, false));
            return Battery.isFull ? Translation.tr("Fully charged") : Battery.onAc ? Translation.tr("Plugged in") : Translation.tr("On battery");
        }
    }
    Rectangle { // power modes
        id: modes
        anchors.horizontalCenter: parent.horizontalCenter
        visible: Battery.profilesKnown
        width: 250; height: 48
        radius: 24
        color: Appearance.m3colors.m3surfaceContainer
        readonly property var list: [
            { profile: PowerProfile.PowerSaver, icon: "energy_savings_leaf", name: Translation.tr("Power saver") },
            { profile: PowerProfile.Balanced, icon: "balance", name: Translation.tr("Balanced") },
            { profile: PowerProfile.Performance, icon: "rocket_launch", name: Translation.tr("Performance") },
        ].filter(m => m.profile !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile)
        readonly property int current: Math.max(0, list.findIndex(m => m.profile === PowerProfiles.profile))
        readonly property real gap: list.length > 1 ? (width - 8 - 40 * list.length) / (list.length - 1) : 0
        Rectangle {
            x: 4 + modes.current * (40 + modes.gap)
            y: 4
            width: 40; height: 40; radius: 20
            color: Appearance.m3colors.m3primary
            Behavior on x { Anim { type: Anim.Emphasized } }
        }
        Repeater {
            model: modes.list
            Rectangle {
                id: mode
                required property var modelData
                required property int index
                readonly property bool on: modes.current === mode.index
                x: 4 + mode.index * (40 + modes.gap)
                y: 4
                width: 40; height: 40; radius: 20
                color: "transparent"
                HoverLayer { hovered: mouse.containsMouse; pressed: mouse.pressed }
                MaterialSymbol { anchors.centerIn: parent; text: mode.modelData.icon; iconSize: 24; fill: mode.on ? 1 : 0; color: mode.on ? Appearance.m3colors.m3onPrimary : Appearance.m3colors.m3onSurfaceVariant }
                MouseArea { id: mouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: PowerProfiles.profile = mode.modelData.profile }
                Accessible.role: Accessible.RadioButton
                Accessible.name: mode.modelData.name
            }
        }
    }
    StyledText {
        anchors.horizontalCenter: parent.horizontalCenter
        visible: modes.visible
        text: modes.list[modes.current].name
        font.pixelSize: Appearance.px(13)
        color: Appearance.m3colors.m3onSurfaceVariant
    }
}
