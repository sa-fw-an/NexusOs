import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.modules.common.effects
import qs.modules.common.widgets.states
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

TabButton {
    id: root
    Accessible.name: root.buttonText
    Keys.onPressed: event => { // Enter as well as Space, like the buttons
        if (event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) return;
        event.accepted = true;
        if (!event.isAutoRepeat) root.click();
    }
    property string buttonText
    property string buttonIcon
    property int rippleDuration: 1200

    property color colBackground: ColorUtils.transparentize(Appearance.colors.colSurfaceContainer)
    property color colBackgroundHover: ColorUtils.transparentize(Appearance.colors.colOnSurface, root.checked ? 1 : 0.95)
    property color colRipple: ColorUtils.transparentize(Appearance.colors.colOnSurface, 0.95)

    PointingHandInteraction {}
    FocusRing { // beside the background: its mask would cut the ring off
        show: root.visualFocus
        offset: -Appearance.spacing.xxs
        baseRadius: Appearance.rounding.normal + Appearance.spacing.xxs
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onPressed: (event) => {
            ripple.start(event.x, event.y, root.width);
            root.click() // Because the MouseArea already consumed the event
            if (!root.visible || !root.enabled) ripple.fade(); // gone by its own click: neither "released" nor "canceled" comes
        }
        onReleased: (event) => {
            ripple.fade();
        }
        onCanceled: () => ripple.fade() // disabled or hidden while held: it stayed for ever
    }

    background: Rectangle {
        id: buttonBackground
        anchors {
            fill: parent
            margins: Appearance.spacing.xxs
        }
        radius: Appearance?.rounding.normal
        implicitHeight: 42
        color: (root.hovered ? root.colBackgroundHover : root.colBackground)
        layer.enabled: true
        layer.effect: OpacityMask {
            maskSource: Rectangle {
                width: buttonBackground.width
                height: buttonBackground.height
                radius: buttonBackground.radius
            }
        }
        
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        Ripple {
            id: ripple
            color: root.colRipple
            duration: root.rippleDuration
        }
    }

    contentItem: Item {
        anchors.centerIn: buttonBackground
        RowLayout {
            anchors.centerIn: parent
            spacing: 0
            
            Loader {
                id: iconLoader
                active: buttonIcon?.length > 0
                sourceComponent: buttonIcon?.length > 0 ? materialSymbolComponent : null
                Layout.rightMargin: Appearance.spacing.xs
            }

            Component {
                id: materialSymbolComponent
                MaterialSymbol {
                    verticalAlignment: Text.AlignVCenter
                    text: buttonIcon
                    iconSize: Appearance.font.pixelSize.huge
                    fill: root.checked ? 1 : 0
                    color: root.checked ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                    Behavior on color {
                        animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                    }
                }
            }
            StyledText {
                id: buttonTextWidget
                verticalAlignment: Text.AlignVCenter
                font.pixelSize: Appearance.font.pixelSize.small
                color: root.checked ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
                text: buttonText
                Behavior on color {
                    animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                }
            }
        }
    }
}