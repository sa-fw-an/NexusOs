import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.motion
import qs.modules.common.panelmotion
import qs.modules.common.widgets.surface

Item {
    id: root
    readonly property bool usePasswordChars: !PolkitService.flow?.responseVisible ?? true
    // the dialog itself holds focus while the field is disabled (fingerprint step, a check in progress), so
    // Esc still cancels: a disabled field drops focus and Esc went nowhere
    focus: true
    Component.onCompleted: if (inputField.enabled) inputField.forceActiveFocus(); else root.forceActiveFocus() // enabled: the prompt was there before the window (after a reload)

    Keys.onPressed: event => { // Esc to close
        if (event.key === Qt.Key_Escape) root.cancel(event);
    }
    // one press answers one question: not passed on to the item behind, not repeated while held, not the next question that just came up
    function cancel(event) {
        if (event) event.accepted = true;
        if (!fresh.running && !event?.isAutoRepeat) PolkitService.cancel();
    }

    property bool details: false
    function submit() {
        if (!PolkitService.responseRequired || !PolkitService.interactionAvailable || fresh.running) return;
        PolkitService.submit(inputField.text);
    }
    Timer { id: fresh; interval: 300 } // an Enter meant for the question before does not answer this one
    Connections {
        target: PolkitService
        // the next question: nothing typed for the one before may go to it
        function onNextRequest() {
            fresh.restart();
            root.details = false;
            inputField.text = "";
            if (inputField.enabled) inputField.forceActiveFocus(); else root.forceActiveFocus();
        }
        // a new request while the last dialog was still fading out uses the same field
        function onActiveChanged() {
            if (!PolkitService.active) return;
            root.details = false;
            inputField.text = "";
            if (inputField.enabled) inputField.forceActiveFocus(); else root.forceActiveFocus();
        }
        function onInteractionAvailableChanged() {
            if (!PolkitService.interactionAvailable) return;
            inputField.text = "";
            if (PolkitService.responseRequired) inputField.forceActiveFocus(); else root.forceActiveFocus();
        }
        // the password prompt comes after the fingerprint try: focus the field when it does
        function onResponseRequiredChanged() { if (PolkitService.responseRequired) inputField.forceActiveFocus(); else root.forceActiveFocus(); }
    }

    Rectangle {
        id: bg
        anchors.fill: parent
        color: Appearance.colors.colScrim
        opacity: motion.fade
    }
    PanelMotion { id: motion; wanted: PolkitService.active }

    // NexusOS: the Settings dialog look (SettingsDialog): card surface, title + description, SettingsTextField,
    // SettingsButtons. Behaviour unchanged (same field, submit / cancel / Esc, focus on new interaction).
    Rectangle {
        id: dialog
        anchors.centerIn: parent
        width: 460
        implicitHeight: dialogColumn.implicitHeight + 48
        height: implicitHeight
        radius: Appearance.rounding.normal
        color: Appearance.m3colors.m3surfaceContainerHigh
        border.width: 1
        border.color: Appearance.colors.colCardBorder
        opacity: motion.fade
        transform: Translate { y: 12 * motion.shift }

        ColumnLayout {
            id: dialogColumn
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: Appearance.spacing.xl
            }
            spacing: Appearance.spacing.l

            RowLayout {
                Layout.fillWidth: true
                spacing: Appearance.spacing.s
                MaterialSymbol {
                    iconSize: 22
                    fill: 1
                    text: "security"
                    color: Appearance.colors.colPrimary
                }
                StyledText {
                    id: titleText
                    Layout.fillWidth: true
                    text: PolkitService.title
                    wrapMode: Text.Wrap
                    font.family: Appearance.font.family.title
                    font.pixelSize: Appearance.font.pixelSize.title
                    font.variableAxes: Appearance.font.variableAxes.title
                    color: Appearance.colors.colOnLayer0
                }
            }

            StyledText {
                Layout.fillWidth: true
                Layout.topMargin: -8
                visible: text.length > 0
                text: PolkitService.cleanMessage
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colSubtext
            }

            RowLayout { // whose password, and the raw action for those who want it
                Layout.fillWidth: true
                Layout.topMargin: -8
                visible: PolkitService.actionId.length > 0
                spacing: Appearance.spacing.s
                StyledText {
                    Layout.fillWidth: true
                    text: PolkitService.account.length > 0 ? Translation.tr("Account: %1").arg(PolkitService.account) : ""
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colOnLayer0
                }
                SettingsButton {
                    label: root.details ? Translation.tr("Hide details") : Translation.tr("Details")
                    onClicked: root.details = !root.details
                }
            }
            StyledText {
                Layout.fillWidth: true
                Layout.topMargin: -8
                visible: root.details && PolkitService.actionId.length > 0
                text: PolkitService.actionId
                wrapMode: Text.WrapAnywhere
                font.family: Appearance.font.family.monospace
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }

            // what PAM says besides the prompt (fingerprint: "Place your finger on the fingerprint reader",
            // "Failed to match fingerprint"), and a refused password. GNOME Shell polkitAgent shows both.
            RowLayout {
                Layout.fillWidth: true
                visible: supplementaryText.text.length > 0
                spacing: Appearance.spacing.s
                readonly property bool isError: PolkitService.lockNote.length > 0 || (PolkitService.supplementary.length > 0 ? PolkitService.supplementaryIsError : PolkitService.failed)
                MaterialSymbol {
                    iconSize: 20
                    text: PolkitService.lockNote.length === 0 && /finger/i.test(PolkitService.supplementary) ? "fingerprint" : parent.isError ? "error" : "info"
                    color: parent.isError ? Appearance.colors.colError : Appearance.colors.colPrimary
                }
                StyledText {
                    id: supplementaryText
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: PolkitService.lockNote.length > 0 ? (PolkitService.failed && PolkitService.lockedUntil === 0 ? Translation.tr("That didn't work. Try again.") + " " : "") + PolkitService.lockNote
                        : PolkitService.supplementary.length > 0 ? PolkitService.supplementary
                        : PolkitService.failed ? Translation.tr("That didn't work. Try again.") : ""
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: parent.isError ? Appearance.colors.colError : Appearance.colors.colOnLayer0
                }
            }

            SettingsTextField {
                id: inputField
                Layout.fillWidth: true
                focus: true
                // nothing to type while PAM waits for the finger (Enter went nowhere)
                enabled: PolkitService.interactionAvailable && PolkitService.responseRequired
                placeholderText: PolkitService.cleanPrompt
                echoMode: root.usePasswordChars ? TextInput.Password : TextInput.Normal
                onAccepted: root.submit();

                Keys.onPressed: event => { // Esc to close
                    if (event.key === Qt.Key_Escape) root.cancel(event);
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Layout.topMargin: Appearance.spacing.xs
                spacing: Appearance.spacing.s
                Item {
                    Layout.fillWidth: true
                }
                SettingsButton {
                    label: Translation.tr("Cancel")
                    onClicked: root.cancel();
                }
                SettingsButton {
                    enabled: PolkitService.interactionAvailable && PolkitService.responseRequired
                    suggested: true
                    label: Translation.tr("Authenticate") // GNOME / KDE polkit dialogs
                    onClicked: root.submit();
                }
            }
        }
    }
}
