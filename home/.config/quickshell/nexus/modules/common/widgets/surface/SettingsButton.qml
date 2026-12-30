import QtQuick
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

// Flat text button. `suggested` = filled accent (primary action), `destructive` = error colour text.
RippleButton {
    id: root
    // (DMS dux-qml-common DFab / SettingsDropdownRow: every control names itself for AT-SPI / Orca)
    Accessible.name: root.label
    property string label: ""
    property bool suggested: false
    property bool destructive: false
    // The answer to a question: a click or key in the first 300 ms after it appears was meant for what was there before
    // (a double click, a held Enter) and is dropped. Counted in drawn frames, so a shell that hangs cannot use them up.
    property bool question: false
    readonly property bool held: guard.running
    function hold() {
        guard.seen = 0;
        guard.running = true;
    }
    onVisibleChanged: if (root.visible && root.question) root.hold()
    onQuestionChanged: if (root.visible && root.question) root.hold()
    FrameAnimation {
        id: guard
        property real seen: 0
        running: false
        onTriggered: {
            guard.seen += Math.min(guard.frameTime, 0.1);
            if (guard.seen >= 0.3) guard.running = false;
        }
    }

    implicitHeight: Appearance.sizes.controlHeight
    implicitWidth: buttonLabel.implicitWidth + 32
    buttonRadius: Appearance.rounding.verysmall
    colBackground: root.suggested ? Appearance.colors.colPrimary : Appearance.colors.colLayer2
    colBackgroundHover: root.suggested ? Appearance.colors.colPrimaryHover : Appearance.colors.colLayer2Hover
    colRipple: root.suggested ? Appearance.colors.colPrimaryActive : Appearance.colors.colLayer2Active
    activeFocusOnTab: true
    // RippleButton fades its fill to transparent when disabled, so a disabled button (polkit "Authenticate") would be
    // only faint text. Keep the flat box and dim the whole button instead (libadwaita: disabled = 50% opacity).
    buttonColor: root.down ? (root.toggled ? ColorUtils.over(root.colBackgroundToggled, root.colRippleToggled) : ColorUtils.over(root.colBackground, root.colRipple))
        : root.toggled ? (root.hovered && root.enabled ? root.colBackgroundToggledHover : root.colBackgroundToggled)
        : (root.hovered && root.enabled ? root.colBackgroundHover : root.colBackground)
    opacity: root.enabled ? 1 : 0.5
    rippleEnabled: false
    ownKeys: true

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (!root.held && !event.isAutoRepeat) root.clicked();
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
        anchors.margins: root.suggested ? 3 : 0
        visible: root.activeFocus
        color: "transparent"
        radius: Math.max(0, root.buttonRadius - anchors.margins)
        border.width: 2
        border.color: root.suggested ? Appearance.colors.colOnPrimary : Appearance.colors.colFocus
    }
    MouseArea { // on top while held: a press that began in that time does not count when it ends later either
        anchors.fill: parent
        visible: root.held
        acceptedButtons: Qt.AllButtons
        cursorShape: Qt.PointingHandCursor
    }
}
