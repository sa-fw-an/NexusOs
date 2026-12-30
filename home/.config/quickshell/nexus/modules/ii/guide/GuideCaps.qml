import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.shortcuts

// The combinations of one shortcut, one below the other: [["Super", "H"], ...]. None: no key is set for it.
Column {
    id: root
    property var combos: []
    property color ink: Appearance.colors.colSubtext
    spacing: Appearance.spacing.xs

    Repeater {
        model: root.combos
        delegate: Row {
            id: combo
            required property var modelData
            required property int index
            spacing: Appearance.spacing.xs
            Repeater {
                model: combo.modelData
                delegate: KeyCap {
                    required property string modelData
                    key: modelData
                }
            }
            StyledText {
                visible: combo.index < root.combos.length - 1
                anchors.verticalCenter: parent.verticalCenter
                text: Translation.tr("or")
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: root.ink
            }
        }
    }
    StyledText {
        visible: root.combos.length === 0
        text: Translation.tr("not set")
        font.pixelSize: Appearance.font.pixelSize.smallie
        color: root.ink
    }
}
