import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

// Flat text button. `suggested` = filled accent (primary action), `destructive` = error colour text.
RippleButton {
    id: root
    // gap-a11y-names (DMS dux-qml-common DFab / SettingsDropdownRow: every control names itself for AT-SPI / Orca)
    Accessible.name: root.label
    property string label: ""
    property bool suggested: false
    property bool destructive: false

    implicitHeight: Appearance.sizes.controlHeight
    implicitWidth: buttonLabel.implicitWidth + 32
    buttonRadius: Appearance.rounding.verysmall
    colBackground: root.suggested ? Appearance.colors.colPrimary : Appearance.colors.colLayer2
    colBackgroundHover: root.suggested ? Appearance.colors.colPrimaryHover : Appearance.colors.colLayer2Hover
    colRipple: root.suggested ? Appearance.colors.colPrimaryActive : Appearance.colors.colLayer2Active
    activeFocusOnTab: true
    // leftovers3: RippleButton fades its fill to transparent when disabled, so a disabled button (polkit "Authenticate")
    // was only faint text. Keep the flat box and dim the whole button instead (libadwaita: disabled = 50% opacity).
    buttonColor: root.toggled ? (root.hovered && root.enabled ? root.colBackgroundToggledHover : root.colBackgroundToggled)
        : (root.hovered && root.enabled ? root.colBackgroundHover : root.colBackground)
    opacity: root.enabled ? 1 : 0.5
    rippleEnabled: false

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            root.clicked();
            event.accepted = true;
        }
    }

    contentItem: StyledText {
        id: buttonLabel
        anchors.centerIn: parent
        text: root.label
        horizontalAlignment: Text.AlignHCenter
        font.pixelSize: Appearance.font.pixelSize.smallie
        font.weight: Font.Medium
        color: root.suggested ? Appearance.colors.colOnPrimary
            : root.destructive ? Appearance.m3colors.m3error : Appearance.colors.colOnLayer1
    }

    Rectangle { // the box edge, as on SettingsSegmented: on a card the fill alone is nearly the same colour (1.05:1)
        anchors.fill: parent
        visible: !root.suggested && !root.activeFocus
        color: "transparent"
        radius: root.buttonRadius
        border.width: 1
        border.color: Appearance.colors.colOutlineVariant
    }
    Rectangle {
        anchors.fill: parent
        visible: root.activeFocus
        color: "transparent"
        radius: root.buttonRadius
        border.width: 2
        border.color: Appearance.colors.colPrimary
    }
}
