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

    component RippleAnim: NumberAnimation {
        duration: rippleDuration
        easing.type: Appearance.animation.elementMoveEnter.type
        easing.bezierCurve: Appearance.animationCurves.standardDecel
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onPressed: (event) => {
            const {x,y} = event
            const stateY = buttonBackground.y;
            rippleAnim.x = x;
            rippleAnim.y = y - stateY;

            const dist = (ox,oy) => ox*ox + oy*oy
            const stateEndY = stateY + buttonBackground.height
            rippleAnim.radius = Math.sqrt(Math.max(dist(0, stateY), dist(0, stateEndY), dist(width, stateY), dist(width, stateEndY)))

            rippleFadeAnim.complete();
            if (ripple.flat) {
                ripple.x = ripple.y = 0;
                ripple.opacity = 1;
            } else rippleAnim.restart();
            root.click() // Because the MouseArea already consumed the event
            if (!root.visible || !root.enabled) rippleFadeAnim.restart(); // gone by its own click: neither "released" nor "canceled" comes
        }
        onReleased: (event) => {
            rippleFadeAnim.restart();
        }
        onCanceled: () => rippleFadeAnim.restart() // disabled or hidden while held: it stayed for ever
    }

    RippleAnim {
        id: rippleFadeAnim
        duration: Appearance.animation.motion.effect(Appearance.animation.motion.slowEffects)
        easing.type: Easing.Linear
        target: ripple
        property: "opacity"
        to: 0
        onStopped: if (ripple.opacity === 0) rippleAnim.stop()
    }

    SequentialAnimation {
        id: rippleAnim

        property real x
        property real y
        property real radius

        PropertyAction {
            target: ripple
            property: "x"
            value: rippleAnim.x
        }
        PropertyAction {
            target: ripple
            property: "y"
            value: rippleAnim.y
        }
        PropertyAction {
            target: ripple
            property: "opacity"
            value: 1
        }
        ParallelAnimation {
            RippleAnim {
                target: ripple
                properties: "implicitWidth,implicitHeight"
                from: 0
                to: rippleAnim.radius * 2
            }
        }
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

        Item {
            id: ripple
            readonly property bool flat: Appearance.reduceMotion // the whole button at once, nothing spreads
            width: ripple.flat ? buttonBackground.width : ripple.implicitWidth
            height: ripple.flat ? buttonBackground.height : ripple.implicitHeight
            opacity: 0

            property real implicitWidth: 0
            property real implicitHeight: 0
            visible: width > 0 && height > 0

            RadialGradient {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: root.colRipple }
                    GradientStop { position: 0.3; color: root.colRipple }
                    GradientStop { position: 0.5; color: ripple.flat ? root.colRipple : Qt.rgba(root.colRipple.r, root.colRipple.g, root.colRipple.b, 0) }
                }
            }

            transform: Translate {
                x: ripple.flat ? 0 : -ripple.width / 2
                y: ripple.flat ? 0 : -ripple.height / 2
            }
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