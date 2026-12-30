import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import QtQuick
import QtQuick.Layouts

// The model asks to do something. This shows what Ai.approveCommand does, whole and as plain text: nothing in the answer can change it.
Rectangle {
    id: root
    required property var messageData
    readonly property var request: root.messageData?.request ?? null
    readonly property bool waiting: root.messageData?.functionPending ?? false
    implicitHeight: column.implicitHeight + 2 * Appearance.spacing.m
    radius: Appearance.rounding.small
    color: Appearance.colors.colLayer2
    border.width: root.waiting ? 2 : 1
    border.color: root.waiting ? Appearance.colors.colPrimary : Appearance.colors.colHairline

    ColumnLayout {
        id: column
        x: Appearance.spacing.m
        y: Appearance.spacing.m
        width: parent.width - 2 * Appearance.spacing.m
        spacing: Appearance.spacing.s
        StyledText {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            font.weight: Font.Medium
            color: Appearance.colors.colOnLayer2
            text: root.request?.title ?? ""
        }
        TextEdit {
            id: what
            Layout.fillWidth: true
            visible: text.length > 0
            text: StringUtils.visible(root.request?.text)
            textFormat: TextEdit.PlainText
            readOnly: true
            selectByMouse: true
            wrapMode: TextEdit.WrapAnywhere
            renderType: Text.NativeRendering
            font.family: Appearance.font.family.monospace
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnLayer2
            selectedTextColor: Appearance.colors.colOnSelected
            selectionColor: Appearance.colors.colSelected
        }
        StyledText {
            Layout.fillWidth: true
            visible: text.length > 0
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colOnLayer1
            text: [what.text.includes("\uFFFD") ? Translation.tr("It holds characters that cannot be seen, shown here as %1.").arg("\uFFFD") : "", root.request?.note ?? ""].filter(t => t).join("\n")
        }
        StyledText {
            visible: !root.waiting
            Layout.fillWidth: true
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colSubtext
            text: root.messageData?.requestState === "allowed" ? Translation.tr("You allowed this.") : Translation.tr("Refused. It was not done.")
        }
        RowLayout {
            visible: root.waiting
            Layout.alignment: Qt.AlignRight
            spacing: Appearance.spacing.s
            SettingsButton { question: true; label: Translation.tr("Reject"); onClicked: Ai.rejectCommand(root.messageData) }
            SettingsButton { question: true; label: Translation.tr("Approve"); suggested: true; onClicked: Ai.approveCommand(root.messageData) }
        }
    }
}
