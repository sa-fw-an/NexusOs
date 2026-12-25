import QtQuick
import qs.modules.common
import qs.modules.common.widgets

// NexusOS search field (the Settings sidebar search): SettingsTextField, 38 px, 18 px search icon.
SettingsTextField {
    id: root
    property string icon: "search"
    implicitHeight: Appearance.sizes.fieldHeight + 2
    startPadding: 38 // the search icon (mirrored for RTL by SettingsTextField)
    placeholderText: "Search"
    // Esc with words in it empties the field; without words the key goes on, to the user of the field and the panel around it
    property bool escClears: true
    Keys.forwardTo: [esc] // asked first, so a handler of the user sees the key only when nothing was cleared
    Keys.onShortcutOverride: event => { if (event.key === Qt.Key_Escape && root.escClears && root.text !== "") event.accepted = true; } // before a Shortcut of the window
    Item {
        id: esc
        Keys.onEscapePressed: event => { if (root.escClears && root.text !== "") root.text = ""; else event.accepted = false; }
    }
    MaterialSymbol {
        anchors.left: parent.left
        anchors.leftMargin: Appearance.spacing.m
        anchors.verticalCenter: parent.verticalCenter
        text: root.icon
        iconSize: 18
        color: Appearance.colors.colSubtext
    }
}
