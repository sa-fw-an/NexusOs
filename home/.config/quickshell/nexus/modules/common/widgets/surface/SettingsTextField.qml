import QtQuick
import QtQuick.Controls
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.common.widgets.states

// Compact single-line text field for settings rows (36 px, flat, accent border when focused).
// `password: true` hides the text and shows a reveal button (DMS DTextField showPasswordToggle / passwordVisible).
TextField {
    id: root
    // (DMS dux-qml-common DFab / SettingsDropdownRow: every control names itself for AT-SPI / Orca)
    readonly property string label: Spoken.join(Spoken.row(root), root.placeholderText)
    Accessible.name: root.label
    Accessible.description: root.Accessible.passwordEdit ? root.label : "" // Qt gives no name for a field with a hidden password
    Accessible.passwordEdit: root.password && !root.passwordVisible
    property bool password: false
    property bool showPasswordToggle: root.password
    property bool passwordVisible: false
    onVisibleChanged: if (!visible) root.passwordVisible = false // the next password starts hidden
    implicitHeight: Appearance.sizes.fieldHeight
    implicitWidth: Appearance.sizes.fieldWidth
    // start / end insets, mirrored for RTL (omarchy Ui/TextField.qml); the reveal button sits at the end
    property real startPadding: 12
    property real endPadding: root.showPasswordToggle ? 40 : 12
    leftPadding: root.LayoutMirroring.enabled ? root.endPadding : root.startPadding
    rightPadding: root.LayoutMirroring.enabled ? root.startPadding : root.endPadding
    echoMode: root.password && !root.passwordVisible ? TextInput.Password : TextInput.Normal
    verticalAlignment: TextInput.AlignVCenter
    color: Appearance.colors.colOnLayer1
    placeholderTextColor: Appearance.colors.colSubtext
    selectionColor: Appearance.colors.colPrimary
    selectedTextColor: Appearance.colors.colOnPrimary
    selectByMouse: true
    font.family: Appearance.font.family.main
    font.pixelSize: Appearance.font.pixelSize.small
    background: Rectangle {
        radius: Appearance.rounding.verysmall
        color: Appearance.colors.colLayer1
        border.width: root.activeFocus ? 2 : 1
        border.color: root.activeFocus ? Appearance.colors.colPrimary : Qt.alpha(Appearance.colors.colOutlineVariant, 0.9)
    }
    Rectangle { // reveal / hide the password
        id: eye
        visible: root.showPasswordToggle
        anchors.right: parent.right
        anchors.rightMargin: Appearance.spacing.xs
        anchors.verticalCenter: parent.verticalCenter
        width: 28
        height: 28
        radius: Appearance.rounding.verysmall - 2
        color: eyeMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
        readonly property string label: root.passwordVisible ? Translation.tr("Hide password") : Translation.tr("Show password")
        function flip(): void { root.passwordVisible = !root.passwordVisible; }
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: eye.label
        Accessible.focusable: true
        Accessible.onPressAction: eye.flip()
        Keys.onPressed: event => {
            if (![Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter].includes(event.key)) return;
            if (!event.isAutoRepeat) eye.flip();
            event.accepted = true;
        }
        FocusRing { show: eye.activeFocus; offset: 0 }
        MaterialSymbol {
            anchors.centerIn: parent
            text: root.passwordVisible ? "visibility_off" : "visibility"
            iconSize: 18
            color: Appearance.colors.colSubtext
        }
        MouseArea {
            id: eyeMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: eye.flip()
        }
        StyledToolTip {
            text: eye.label
            extraVisibleCondition: eyeMouse.containsMouse
        }
    }
}
