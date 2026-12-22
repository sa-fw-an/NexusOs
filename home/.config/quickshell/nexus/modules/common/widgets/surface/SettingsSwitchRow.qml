import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

// Row with a switch; the whole row toggles. Emits toggled(newValue) instead of changing itself.
SettingsRow {
    id: root
    // gap-a11y-names (DMS dux-qml-common DFab / SettingsDropdownRow: every control names itself for AT-SPI / Orca)
    Accessible.role: Accessible.CheckBox
    Accessible.checkable: true
    Accessible.checked: root.checked
    Accessible.onToggleAction: root.clicked()
    property bool checked: false
    signal toggled(bool value)
    clickable: true
    onClicked: root.toggled(!root.checked)

    StyledSwitch {
        checked: root.checked
        enabled: root.enabled
        focusPolicy: Qt.NoFocus
        // the row's MouseArea handles clicks
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.clicked()
        }
    }
}
