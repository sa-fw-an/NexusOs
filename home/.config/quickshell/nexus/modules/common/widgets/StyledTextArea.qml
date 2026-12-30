import qs.modules.common
import QtQuick
import QtQuick.Controls

/**
 * Does not include visual layout, but includes the easily neglected colors.
 */
TextArea {
    id: root
    Accessible.name: root.placeholderText
    renderType: Text.NativeRendering
    selectedTextColor: Appearance.colors.colOnSelected
    selectionColor: Appearance.colors.colSelected
    placeholderTextColor: Appearance.colors.colSubtext
    color: Appearance.colors.colOnLayer0
    font {
        family: Appearance.font.family.main
        pixelSize: Appearance?.font.pixelSize.small ?? 15
        hintingPreference: Font.PreferFullHinting
        variableAxes: Appearance.font.variableAxes.main
    }
}
