import QtQuick
import qs.modules.common

ToolbarButton {
    id: iconBtn
    Accessible.name: iconBtn.spokenTip // `text` is the name of the icon
    implicitWidth: height

    colBackgroundToggled: Appearance.colors.colSelected
    colBackgroundToggledHover: Appearance.colors.colSelectedHover
    colRippleToggled: Appearance.colors.colSecondaryContainerActive
    property color colText: toggled ? Appearance.colors.colOnSelected : Appearance.colors.colOnSurfaceVariant

    contentItem: MaterialSymbol {
        anchors.centerIn: parent
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        iconSize: 22
        text: iconBtn.text
        color: iconBtn.colText
        animateChange: true
    }
}
