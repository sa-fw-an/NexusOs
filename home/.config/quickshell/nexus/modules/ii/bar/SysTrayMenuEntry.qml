import qs.modules.common.menu
import QtQuick
import Quickshell

// One entry of a tray app's own menu, drawn as a shared menu row
MenuRow {
    id: root
    required property QsMenuEntry menuEntry

    signal dismiss()
    signal openSubmenu(handle: QsMenuHandle)

    separator: root.menuEntry.isSeparator
    text: root.menuEntry.text
    image: root.menuEntry.icon
    submenu: root.menuEntry.hasChildren
    radio: root.menuEntry.buttonType === QsMenuButtonType.RadioButton
    checked: root.menuEntry.buttonType !== QsMenuButtonType.None && root.menuEntry.checkState === Qt.Checked
    partial: root.menuEntry.buttonType === QsMenuButtonType.CheckBox && root.menuEntry.checkState === Qt.PartiallyChecked
    // an entry the app greys out (dbusmenu "enabled": false) is dimmed and cannot be clicked
    enabled: root.menuEntry.enabled

    onActivated: {
        if (root.menuEntry.hasChildren) { root.openSubmenu(root.menuEntry); return; }
        root.menuEntry.triggered();
        root.dismiss();
    }
}
