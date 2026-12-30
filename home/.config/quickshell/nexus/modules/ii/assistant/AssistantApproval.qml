import qs.services
import qs.services.assistant
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

// The agent asks before it does something: exactly what, and one button for each answer it accepts.
Rectangle {
    id: root
    required property var entry
    readonly property bool waiting: root.entry.status === "waiting"
    implicitHeight: column.implicitHeight + 2 * Appearance.spacing.m
    radius: Appearance.rounding.card
    color: Appearance.colors.colLayer2
    border.width: root.waiting ? 2 : 1
    border.color: root.waiting ? Appearance.colors.colPrimary : Appearance.colors.colHairline

    ColumnLayout {
        id: column
        x: Appearance.spacing.m
        y: Appearance.spacing.m
        width: parent.width - 2 * Appearance.spacing.m
        spacing: Appearance.spacing.s
        RowLayout {
            spacing: Appearance.spacing.s
            MaterialSymbol {
                text: ({ waiting: "front_hand", allowed: "check_circle", refused: "block" })[root.entry.status] ?? "timer_off"
                iconSize: 20
                color: root.waiting ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
            }
            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                font.weight: Font.Medium
                color: Appearance.colors.colOnLayer2
                text: root.waiting ? Translation.tr("%1 wants to do this").arg(Assistant.name)
                    : root.entry.status === "allowed" ? Translation.tr("You answered: %1").arg(root.entry.options[0]?.name ?? "")
                    : root.entry.status === "refused" ? Translation.tr("Refused. It was not done.")
                    : Translation.tr("Not answered in time. It was not done.")
            }
        }
        StyledText {
            visible: text.length > 0
            Layout.fillWidth: true
            text: root.entry.text
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colOnLayer1
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: Math.min(what.implicitHeight, 240)
            radius: Appearance.rounding.verysmall
            color: Appearance.colors.colLayer1
            border.width: 1
            border.color: Appearance.colors.colHairline
            ScrollView {
                anchors.fill: parent
                contentWidth: availableWidth
                clip: true
                TextEdit {
                    id: what
                    width: parent.width
                    padding: Appearance.spacing.s
                    text: root.entry.detail
                    textFormat: TextEdit.PlainText
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.WrapAnywhere
                    renderType: Text.NativeRendering
                    font.family: Appearance.font.family.monospace
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Appearance.colors.colOnLayer2
                    selectedTextColor: Appearance.colors.colOnSelected
                    selectionColor: Appearance.colors.colSelected
                }
            }
        }
        StyledText {
            visible: root.waiting && what.implicitHeight > 240
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: Translation.tr("There is more: scroll down in the box to read all of it.")
            font.pixelSize: Appearance.font.pixelSize.smallie
            color: Appearance.colors.colOnLayer1
        }
        Flow {
            visible: root.waiting
            Layout.fillWidth: true
            spacing: Appearance.spacing.s
            Repeater {
                model: root.waiting ? root.entry.options : []
                SettingsButton {
                    required property var modelData
                    label: modelData.name ?? modelData.optionId
                    question: true // it may appear under the pointer
                    onClicked: Assistant.answerApproval(root.entry, modelData)
                }
            }
        }
    }
}
