import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.motion
import qs.modules.common.widgets.surface

Item {
    id: root
    readonly property bool usePasswordChars: !PolkitService.flow?.responseVisible ?? true
    // lock2: the dialog itself holds focus while the field is disabled (fingerprint step, a check in progress), so
    // Esc still cancels: a disabled field drops focus and Esc went nowhere
    focus: true
    Component.onCompleted: if (!inputField.enabled) root.forceActiveFocus()

    Keys.onPressed: event => { // Esc to close
        if (event.key === Qt.Key_Escape) {
            PolkitService.cancel();
        }
    }

    function submit() {
        if (!PolkitService.responseRequired || !PolkitService.interactionAvailable) return;
        PolkitService.submit(inputField.text);
    }
    Connections {
        target: PolkitService
        function onInteractionAvailableChanged() {
            if (!PolkitService.interactionAvailable) return;
            inputField.text = "";
            if (PolkitService.responseRequired) inputField.forceActiveFocus(); else root.forceActiveFocus();
        }
        // lock2: the password prompt comes after the fingerprint try: focus the field when it does
        function onResponseRequiredChanged() { if (PolkitService.responseRequired) inputField.forceActiveFocus(); else root.forceActiveFocus(); }
    }

    Rectangle {
        id: bg
        anchors.fill: parent
        color: Appearance.colors.colScrim
        opacity: dialog.on ? 1 : 0
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
    }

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
        // symmetric enter (EmphasizedDecel) and exit (EmphasizedAccel) on the motion tokens
        property bool entered: false
        readonly property bool on: entered && PolkitService.active
        Component.onCompleted: entered = true
        opacity: on ? 1 : 0
        scale: on ? 1 : 0.97
        Behavior on opacity { Anim { type: PolkitService.active ? Anim.EmphasizedDecel : Anim.EmphasizedAccel } }
        Behavior on scale { Anim { type: PolkitService.active ? Anim.EmphasizedDecel : Anim.EmphasizedAccel } }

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
                    text: Translation.tr("Authentication")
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

            // lock2: what PAM says besides the prompt (fingerprint: "Place your finger on the fingerprint reader",
            // "Failed to match fingerprint"), and a refused password. GNOME Shell polkitAgent shows both.
            RowLayout {
                Layout.fillWidth: true
                visible: supplementaryText.text.length > 0
                spacing: Appearance.spacing.s
                readonly property bool isError: PolkitService.supplementary.length > 0 ? PolkitService.supplementaryIsError : PolkitService.failed
                MaterialSymbol {
                    iconSize: 20
                    text: /finger/i.test(PolkitService.supplementary) ? "fingerprint" : parent.isError ? "error" : "info"
                    color: parent.isError ? Appearance.colors.colError : Appearance.colors.colPrimary
                }
                StyledText {
                    id: supplementaryText
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: PolkitService.supplementary.length > 0 ? PolkitService.supplementary
                        : PolkitService.failed ? Translation.tr("That didn't work. Try again.") : ""
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: parent.isError ? Appearance.colors.colError : Appearance.colors.colOnLayer0
                }
            }

            SettingsTextField {
                id: inputField
                Layout.fillWidth: true
                focus: true
                // lock2: nothing to type while PAM waits for the finger (Enter went nowhere)
                enabled: PolkitService.interactionAvailable && PolkitService.responseRequired
                placeholderText: PolkitService.cleanPrompt
                echoMode: root.usePasswordChars ? TextInput.Password : TextInput.Normal
                onAccepted: root.submit();

                Keys.onPressed: event => { // Esc to close
                    if (event.key === Qt.Key_Escape) {
                        PolkitService.cancel();
                    }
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
                    onClicked: PolkitService.cancel();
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
