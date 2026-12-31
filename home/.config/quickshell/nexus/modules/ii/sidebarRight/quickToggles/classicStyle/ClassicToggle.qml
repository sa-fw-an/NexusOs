import QtQuick
import qs.modules.common
import qs.modules.common.models.quickToggles
import qs.modules.common.widgets

// A switch of modules/common/models/quickToggles as a round button
QuickToggleButton {
    id: root
    required property QuickToggleModel model
    property string logo: "" // a picture instead of the symbol
    visible: model.available
    toggled: model.toggled
    buttonIcon: model.icon
    onClicked: model.mainAction()
    altAction: model.altAction
    Loader {
        anchors.centerIn: parent
        active: root.logo !== ""
        sourceComponent: CustomIcon {
            source: root.logo
            width: 16
            height: 16
            colorize: true
            color: root.toggled ? Appearance.m3colors.m3onPrimary : Appearance.colors.colOnLayer1
            Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
        }
    }
    StyledToolTip { text: root.model.tooltipText }
}
