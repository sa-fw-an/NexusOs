pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.services.dashboard
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import qs.modules.common.motion
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.UPower

// Dashboard power card: battery status on one line, the power mode as a flat segmented row.
// Reference: DankMaterialShell Modules/DBar/Popouts/BatteryPowerProfile.qml ("segments" style: one button group
// bound to PowerProfileWatcher, Accessible.Grouping "Power profile", RadioButton cells, Left / Right step + apply)
// and BatteryPopoutContent.qml (percent + state + health). GNOME 49 Quick Settings: "Plugged in, not charging".
// Look = SettingsSegmented (modules/common/widgets/surface) with the segments stretched to the card width.
Rectangle {
    id: root
    readonly property var dev: UPower.displayDevice
    readonly property var modes: [
        { label: Translation.tr("Saver"), icon: "energy_savings_leaf", value: PowerProfile.PowerSaver, name: Translation.tr("Power saver") },
        { label: Translation.tr("Balanced"), icon: "balance", value: PowerProfile.Balanced, name: Translation.tr("Balanced") },
        { label: Translation.tr("Performance"), icon: "speed", value: PowerProfile.Performance, name: Translation.tr("Performance") }
    ].filter(m => m.value !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile)
    readonly property int current: Battery.profilesKnown ? root.modes.findIndex(m => m.value === PowerProfiles.profile) : -1
    Component.onCompleted: Battery.checkProfiles()
    Connections { // the panel is built once and stays: ask at every opening
        target: Dashboard
        function onOpenChanged() { if (Dashboard.open) Battery.checkProfiles(); }
    }
    Timer { running: Dashboard.open && !Battery.profilesKnown; interval: 2000; repeat: true; onTriggered: Battery.checkProfiles() } // it may come back

    readonly property string batteryLine: {
        if (!Battery.available) return Battery.profilesKnown ? Translation.tr("Power mode") : Translation.tr("Power modes aren't available");
        const pct = `${Math.round(Battery.percentage * 100)}%`;
        let st;
        if (Battery.isCharging) {
            const t = DateTime.lengthText(Battery.timeToFull);
            st = t ? Translation.tr("Charging · %1 to full").arg(t) : Translation.tr("Charging");
        } else if (Battery.isPluggedIn || !UPower.onBattery) {
            st = root.dev.state === UPowerDeviceState.FullyCharged ? Translation.tr("Fully charged") : Translation.tr("Plugged in, not charging");
        } else {
            const t = DateTime.lengthText(Battery.timeToEmpty);
            st = t ? Translation.tr("%1 left").arg(t) : Translation.tr("On battery");
        }
        return `${pct} · ${st}`;
    }

    function choose(i) {
        const m = root.modes[i];
        if (m) PowerProfiles.profile = m.value;
    }

    implicitHeight: col.implicitHeight + 24
    radius: Appearance.rounding.card
    color: Appearance.colors.colCard
    border.width: 1
    border.color: Appearance.colors.colCardBorder

    ColumnLayout {
        id: col
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
        spacing: Appearance.spacing.s

        RowLayout { // battery: icon, percent + state, health; click = Settings › Power
            Layout.fillWidth: true
            spacing: Appearance.spacing.s
            MaterialSymbol {
                text: !Battery.available ? "bolt" : Battery.isCharging ? "battery_charging_full"
                    : Battery.percentage > 0.9 ? "battery_full" : Battery.percentage > 0.5 ? "battery_5_bar"
                    : Battery.percentage > 0.2 ? "battery_3_bar" : "battery_alert"
                iconSize: 18
                fill: 1
                color: Battery.isLowAndNotCharging ? Appearance.m3colors.m3error : Appearance.colors.colOnLayer1
            }
            StyledText {
                id: line
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: root.batteryLine
                color: Appearance.colors.colOnLayer1
                font.pixelSize: Appearance.font.pixelSize.smallie
                Accessible.role: Accessible.StaticText
                Accessible.name: text
            }
        }
        StyledText { // what "health" means, in words; red only once the battery is worn enough to replace
            Layout.fillWidth: true
            Layout.topMargin: -4
            Layout.leftMargin: 18 + Appearance.spacing.s
            visible: Battery.available && Battery.health > 0
            readonly property bool worn: Battery.health < 40
            text: worn ? Translation.tr("Holds %1% of its original charge. Time to replace it.").arg(Math.round(Battery.health))
                : Translation.tr("Holds %1% of its original charge").arg(Math.round(Battery.health))
            wrapMode: Text.Wrap
            color: worn ? Appearance.m3colors.m3error : Appearance.colors.colSubtext
            font.pixelSize: Appearance.font.pixelSize.smaller
        }

        Rectangle { // the segmented row (SettingsSegmented look, stretched)
            id: seg
            Layout.fillWidth: true
            implicitHeight: Appearance.sizes.controlHeight
            visible: Battery.profilesKnown // no power service: no mode to show or choose
            radius: Appearance.rounding.verysmall
            color: Appearance.colors.colLayer1
            border.width: 1
            border.color: Qt.alpha(Appearance.colors.colOutlineVariant, 0.8)
            Accessible.role: Accessible.Grouping
            Accessible.name: Translation.tr("Power mode")
            // DMS stepWithArrows: Left / Right move the selection and apply it
            Keys.onPressed: event => {
                if (event.key !== Qt.Key_Left && event.key !== Qt.Key_Right) return;
                const n = root.modes.length;
                const next = (Math.max(0, root.current) + ((event.key === Qt.Key_Right) !== Translation.rightToLeft ? 1 : n - 1)) % n;
                root.choose(next);
                rep.itemAt(next)?.forceActiveFocus(Qt.TabFocusReason);
                event.accepted = true;
            }
            RowLayout {
                anchors.fill: parent
                anchors.margins: Appearance.spacing.xxs
                spacing: Appearance.spacing.xxs
                Repeater {
                    id: rep
                    model: root.modes
                    delegate: Rectangle {
                        id: cell
                        required property var modelData
                        required property int index
                        readonly property bool active: cell.index === root.current
                        // share the width by content (GNOME / DMS segmented rows), so "Performance" fits the box; the
                        // icon steps aside when a long translation still won't fit
                        readonly property bool roomy: cell.width >= segIcon.width + segLabel.implicitWidth + 4 + 12
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Layout.preferredWidth: segIcon.width + segLabel.implicitWidth + 4 + 16
                        radius: Appearance.rounding.verysmall - 2
                        color: cell.active ? Appearance.colors.colSelected : "transparent"
                        Behavior on color { CAnim { baseDuration: Appearance.animation.motion.fastEffects } }
                        HoverLayer {
                            hovered: cellMouse.containsMouse && !cell.active
                            pressed: cellMouse.pressed
                        }
                        activeFocusOnTab: true
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: cell.modelData.name
                        Accessible.checkable: true
                        Accessible.checked: cell.active
                        Accessible.onPressAction: root.choose(cell.index)
                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                root.choose(cell.index);
                                event.accepted = true;
                            }
                        }
                        Rectangle { // keyboard focus ring
                            anchors.fill: parent
                            anchors.margins: cell.active ? 2 : 0
                            visible: cell.activeFocus
                            color: "transparent"
                            radius: parent.radius
                            border.width: 2
                            border.color: cell.active ? Appearance.colors.colOnSelected : Appearance.colors.colFocus
                        }
                        Row {
                            anchors.centerIn: parent
                            spacing: 4
                            MaterialSymbol {
                                id: segIcon
                                anchors.verticalCenter: parent.verticalCenter
                                visible: cell.roomy
                                text: cell.modelData.icon
                                iconSize: 16
                                fill: cell.active ? 1 : 0
                                color: cell.active ? Appearance.colors.colOnSelected : Appearance.colors.colOnLayer1
                            }
                            StyledText {
                                id: segLabel
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, cell.width - 8)
                                elide: Text.ElideRight
                                text: cell.modelData.label
                                font.pixelSize: Appearance.font.pixelSize.smaller
                                font.weight: cell.active ? Font.Medium : Font.Normal
                                color: cell.active ? Appearance.colors.colOnSelected : Appearance.colors.colOnLayer1
                            }
                        }
                        MouseArea {
                            id: cellMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.choose(cell.index)
                        }
                        PopupToolTip {
                            extraVisibleCondition: cellMouse.containsMouse
                            text: cell.modelData.name
                        }
                    }
                }
            }
        }
    }
    MouseArea { // the battery line opens Settings › Power (the segmented row keeps its own clicks)
        id: battery
        function openPage() { Quickshell.execDetached(["qs", "-c", "nexus", "ipc", "call", "settings", "open", "Power"]); }
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: root.batteryLine
        Accessible.onPressAction: battery.openPage()
        Keys.onReturnPressed: battery.openPage()
        Keys.onEnterPressed: battery.openPage()
        Keys.onSpacePressed: battery.openPage()
        FocusRing { show: battery.activeFocus; offset: 0; baseRadius: root.radius }
        x: 0; y: 0; width: parent.width; height: col.y + line.parent.height + 4
        cursorShape: Qt.PointingHandCursor
        onClicked: battery.openPage()
    }
}
