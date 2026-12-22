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
    MaterialSymbol {
        anchors.left: parent.left
        anchors.leftMargin: Appearance.spacing.m
        anchors.verticalCenter: parent.verticalCenter
        text: root.icon
        iconSize: 18
        color: Appearance.colors.colSubtext
    }
}
