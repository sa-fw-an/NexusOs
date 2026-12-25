import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

// A plain message from the sidebar itself, with the buttons that solve it.
Rectangle {
    id: root
    property string icon
    property string text
    property string quote: ""
    default property alias buttons: buttonRow.data
    implicitHeight: column.implicitHeight + 2 * Appearance.spacing.m
    radius: Appearance.rounding.card
    color: Appearance.colors.colLayer2
    border.width: 1
    border.color: Appearance.colors.colHairline
    ColumnLayout {
        id: column
        x: Appearance.spacing.m
        y: Appearance.spacing.m
        width: parent.width - 2 * Appearance.spacing.m
        spacing: Appearance.spacing.s
        RowLayout {
            spacing: Appearance.spacing.s
            MaterialSymbol { Layout.alignment: Qt.AlignTop; text: root.icon; iconSize: 20; color: Appearance.colors.colSubtext }
            StyledText {
                Layout.fillWidth: true
                text: root.text
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.smallie
                color: Appearance.colors.colOnLayer1
            }
        }
        StyledText {
            visible: root.quote.length > 0
            Layout.fillWidth: true
            text: root.quote
            textFormat: Text.PlainText
            wrapMode: Text.Wrap
            maximumLineCount: 12
            elide: Text.ElideRight
            color: Appearance.colors.colOnLayer2
        }
        Flow {
            id: buttonRow
            Layout.fillWidth: true
            visible: children.some(c => c.visible)
            spacing: Appearance.spacing.s
        }
    }
}
