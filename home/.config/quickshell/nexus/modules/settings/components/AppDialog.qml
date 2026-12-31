import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services

// Asks for one installed app: search, choose, and one button. Enter takes the chosen (or first) match
SettingsDialog {
    id: root
    property string action: Translation.tr("Add")
    property alias isAdded: picker.isAdded     // apps that are in the list already
    property alias addedText: picker.addedText
    signal chosen(string id, string name)
    width: 480
    onOpened: {
        picker.clear();
        picker.picked = "";
        picker.focusSearch();
    }
    AppPicker {
        id: picker
        Layout.fillWidth: true
        onSearched: picker.picked = "" // the app picked before may not be in the list any more
        onChosen: app => picker.picked = app.id
        onAccepted: if (picker.picked) okButton.clicked()
    }
    buttons: [
        Item { Layout.fillWidth: true },
        SettingsButton { label: Translation.tr("Cancel"); onClicked: root.close() },
        SettingsButton {
            id: okButton
            label: root.action
            suggested: true
            enabled: picker.picked.length > 0
            onClicked: {
                root.chosen(picker.picked, DesktopEntries.byId(picker.picked)?.name ?? picker.picked);
                root.close();
            }
        }
    ]
}
