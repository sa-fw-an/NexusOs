import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import qs.modules.common

TextField {
    id: filterField
    Accessible.name: filterField.placeholderText

    property alias colBackground: background.color

    Layout.fillHeight: true
    implicitWidth: 200
    padding: Appearance.spacing.s

    placeholderTextColor: Appearance.colors.colSubtext
    color: Appearance.colors.colOnLayer1
    font {
        family: Appearance.font.family.main
        pixelSize: Appearance.font.pixelSize.small
        hintingPreference: Font.PreferFullHinting
        variableAxes: Appearance.font.variableAxes.main
    }
    renderType: Text.NativeRendering
    selectedTextColor: Appearance.colors.colOnSelected
    selectionColor: Appearance.colors.colSelected

    background: Rectangle {
        id: background
        color: Appearance.colors.colLayer1
        radius: Appearance.rounding.full
    }
}
