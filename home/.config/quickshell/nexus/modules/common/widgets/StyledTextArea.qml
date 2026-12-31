import qs.modules.common
import QtQuick
import QtQuick.Controls

/**
 * Does not include visual layout, but includes the easily neglected colors.
 */
TextArea {
    id: root
    Accessible.name: root.placeholderText
    property bool tabLeaves: false // Tab goes on to the next control instead of writing a tab: for a field in the middle of a panel
    Keys.onPressed: event => {
        if (!root.tabLeaves || (event.key !== Qt.Key_Tab && event.key !== Qt.Key_Backtab) || (event.modifiers & Qt.ControlModifier)) return;
        const back = event.key === Qt.Key_Backtab || !!(event.modifiers & Qt.ShiftModifier);
        event.accepted = true;
        root.nextItemInFocusChain(!back)?.forceActiveFocus(back ? Qt.BacktabFocusReason : Qt.TabFocusReason);
    }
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
