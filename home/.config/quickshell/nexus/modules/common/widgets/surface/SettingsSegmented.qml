import qs.modules.common.widgets.states
import qs.modules.common.motion
import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

// Flat segmented control: options [{ label, value }], highlights currentValue, emits selected(value).
Rectangle {
    id: root
    // (DMS dux-qml-common DFab / SettingsDropdownRow: every control names itself for AT-SPI / Orca)
    Accessible.role: Accessible.Grouping
    Accessible.name: Spoken.row(root)
    property var options: []
    property var currentValue
    signal selected(var value)
    // WAI-ARIA radio group / GTK toggle groups: one Tab stop for the whole control (the selected segment),
    // Left / Right / Home / End move between segments, Space / Enter (main or keypad) picks one
    readonly property int activeIndex: root.options.findIndex(o => JSON.stringify(o.value) === JSON.stringify(root.currentValue))

    implicitHeight: Appearance.sizes.controlHeight
    implicitWidth: segRow.implicitWidth + 4
    radius: Appearance.rounding.verysmall
    color: Appearance.colors.colLayer1
    border.width: 1
    border.color: Qt.alpha(Appearance.colors.colOutlineVariant, 0.8)

    RowLayout {
        id: segRow
        anchors.fill: parent
        anchors.margins: Appearance.spacing.xxs
        spacing: Appearance.spacing.xxs
        Repeater {
            id: segRepeater
            model: root.options
            delegate: Rectangle {
                id: seg
                required property var modelData
                required property int index
                readonly property bool active: JSON.stringify(root.currentValue) === JSON.stringify(seg.modelData.value)
                Accessible.role: Accessible.RadioButton // (DMS BatteryPowerProfile cells)
                Accessible.name: seg.modelData.label
                Accessible.checkable: true
                Accessible.checked: seg.active
                Accessible.focusable: true
                Accessible.onPressAction: root.selected(seg.modelData.value)
                Layout.fillHeight: true
                implicitWidth: segText.implicitWidth + 24
                radius: Appearance.rounding.verysmall - 2
                color: seg.active ? Appearance.colors.colSelected : "transparent"
                Behavior on color {
                    CAnim { baseDuration: Appearance.animation.motion.fastEffects }
                }
                HoverLayer {
                    hovered: segMouse.containsMouse && !seg.active
                    pressed: segMouse.pressed
                }
                activeFocusOnTab: seg.active || (root.activeIndex < 0 && seg.index === 0)
                Keys.onPressed: event => {
                    const k = event.key;
                    if (k === Qt.Key_Space || k === Qt.Key_Return || k === Qt.Key_Enter) {
                        root.selected(seg.modelData.value);
                        event.accepted = true;
                    } else if (k === Qt.Key_Left || k === Qt.Key_Right || k === Qt.Key_Home || k === Qt.Key_End) {
                        const n = root.options.length;
                        const i = k === Qt.Key_Home ? 0 : k === Qt.Key_End ? n - 1
                            : Math.max(0, Math.min(n - 1, seg.index + ((k === Qt.Key_Left) !== seg.LayoutMirroring.enabled ? -1 : 1)));
                        segRepeater.itemAt(i)?.forceActiveFocus(Qt.TabFocusReason);
                        event.accepted = true;
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: seg.active ? 2 : 0
                    visible: seg.activeFocus
                    color: "transparent"
                    radius: parent.radius
                    border.width: 2
                    border.color: seg.active ? Appearance.colors.colOnSelected : Appearance.colors.colFocus
                }
                StyledText {
                    id: segText
                    anchors.centerIn: parent
                    text: seg.modelData.label
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    font.weight: seg.active ? Font.Medium : Font.Normal
                    color: seg.active ? Appearance.colors.colOnSelected : Appearance.colors.colOnLayer1
                }
                MouseArea {
                    id: segMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.selected(seg.modelData.value)
                }
            }
        }
    }
}
