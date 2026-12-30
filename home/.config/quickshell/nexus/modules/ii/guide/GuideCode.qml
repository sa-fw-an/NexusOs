import QtQuick
import qs.modules.common
import qs.modules.common.widgets

// Something to type, inside a sentence.
Rectangle {
    id: root
    property alias text: label.text
    property color ink: Appearance.colors.colOnLayer1
    implicitWidth: label.implicitWidth + 2 * Appearance.spacing.xs
    implicitHeight: label.implicitHeight + Appearance.spacing.xxs
    radius: Appearance.rounding.verysmall
    color: Appearance.colors.colLayer2
    StyledText {
        id: label
        anchors.centerIn: parent
        shouldUseNumberFont: false
        font.family: Appearance.font.family.monospace
        font.variableAxes: ({})
        font.pixelSize: Appearance.font.pixelSize.smallie
        color: root.ink
    }
}
