import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.effects
import QtQuick
import QtQuick.Controls
import qs.modules.common.widgets.states

/**
 * A button with ripple effect similar to in Material Design.
 */
Button {
    id: root
    // (DMS dux-qml-common DFab / SettingsDropdownRow: every control names itself for AT-SPI / Orca)
    Accessible.name: root.text || root.buttonText || Spoken.words(root.contentItem) || root.spokenTip
    // "On" in words: Qt writes its own `checked` over ours, and that is always off here
    Accessible.description: Spoken.join(root.toggled ? Translation.tr("On") : "", root.spokenTip !== Accessible.name ? root.spokenTip : "")
    property string spokenTip: "" // of the tooltip in it, which tells it here
    property bool toggled
    property string buttonText
    property bool pointingHandCursor: true
    property real buttonRadius: Appearance?.rounding?.small ?? 4
    property real buttonRadiusPressed: buttonRadius
    property real buttonEffectiveRadius: root.down ? root.buttonRadiusPressed : root.buttonRadius
    property int rippleDuration: 1200
    property bool rippleEnabled: true
    property var downAction // When left clicking (down)
    property var releaseAction // When the left press ends, wherever and however: to let a key go. What a click does belongs in onClicked
    property var altAction // When right clicking
    property var middleClickAction // When middle clicking
    property bool ownKeys: false // answers Enter and Space by itself
    Keys.onPressed: (event) => { // Enter as well as Space; what acts on the press has no click for the keys to give
        if (root.ownKeys || root.releaseAction || !root.visualFocus) return;
        const enter = event.key === Qt.Key_Return || event.key === Qt.Key_Enter;
        if (!enter && !(event.key === Qt.Key_Space && root.downAction)) return;
        event.accepted = true;
        if (event.isAutoRepeat) return;
        if (root.downAction) root.downAction();
        root.click();
    }

    property color colBackground: ColorUtils.transparentize(Appearance?.colors.colLayer1Hover, 1) || "transparent"
    property color colBackgroundHover: Appearance?.colors.colLayer1Hover ?? "#E5DFED"
    property color colBackgroundToggled: Appearance?.colors.colPrimary ?? "#65558F"
    property color colBackgroundToggledHover: Appearance?.colors.colPrimaryHover ?? "#77699C"
    property color colRipple: Appearance?.colors.colLayer1Active ?? "#D6CEE2"
    property color colRippleToggled: Appearance?.colors.colPrimaryActive ?? "#D6CEE2"

    opacity: root.enabled ? 1 : 0.4
    readonly property bool flatPressed: root.down && !root.rippleEnabled // no ripple: the fill answers the press
    property color buttonColor: ColorUtils.transparentize(root.toggled ? 
        (root.flatPressed ? ColorUtils.over(colBackgroundToggled, colRippleToggled) :
            root.hovered ? colBackgroundToggledHover : 
            colBackgroundToggled) :
        (root.flatPressed ? ColorUtils.over(colBackground, colRipple) :
            root.hovered ? ColorUtils.over(colBackground, colBackgroundHover) : 
            colBackground), root.enabled ? 0 : 1)
    property color rippleColor: root.toggled ? colRippleToggled : colRipple

    function startRipple(x, y) {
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
    }

    component RippleAnim: NumberAnimation {
        duration: rippleDuration
        easing.type: Appearance?.animation.elementMoveEnter.type
        easing.bezierCurve: Appearance?.animationCurves.standardDecel
    }

    MouseArea {
        // moving away takes the press back, coming back takes it up again (GTK, Windows, macOS); a few px beside the button still count
        property bool holding: false
        function over(event) { return event.x >= -4 && event.y >= -4 && event.x <= width + 4 && event.y <= height + 4 }
        onPositionChanged: (event) => {
            if (!holding || over(event) === root.down) return;
            root.down = !root.down;
            if (!root.rippleEnabled) return;
            if (root.down) root.startRipple(event.x, event.y);
            else rippleFadeAnim.restart();
        }
        anchors.fill: parent
        cursorShape: root.pointingHandCursor ? Qt.PointingHandCursor : Qt.ArrowCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        onPressed: (event) => { 
            if(event.button === Qt.RightButton) {
                if (root.altAction) root.altAction(event);
                return;
            }
            if(event.button === Qt.MiddleButton) {
                if (root.middleClickAction) root.middleClickAction();
                return;
            }
            holding = true
            root.down = true
            if (root.rippleEnabled) root.startRipple(event.x, event.y);
            if (root.downAction) root.downAction();
            if (!root.visible || !root.enabled) canceled(); // gone by its own action: neither "released" nor "canceled" comes
        }
        onReleased: (event) => {
            if (event.button != Qt.LeftButton || !holding) return;
            const hit = over(event);
            letGo();
            if (hit) root.click() // Because the MouseArea already consumed the event
        }
        onCanceled: () => { // canceled() has no argument
            if (holding) letGo();
        }
        function letGo() {
            holding = false
            if (root.rippleEnabled && root.down) rippleFadeAnim.restart();
            root.down = false
            if (root.releaseAction) root.releaseAction();
        }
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
        radius: root.buttonEffectiveRadius
        implicitHeight: 30

        color: root.buttonColor
        border.width: Appearance.highContrast && root.buttonColor.a > 0.05 ? 1 : 0
        border.color: Appearance.colors.colOutline
        Behavior on color {
            animation: Appearance?.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        // The mask only clips the ripple: skip the offscreen layer (an FBO + extra pass per
        // button) unless a ripple is actually showing.
        layer.enabled: ripple.visible && ripple.opacity > 0
        layer.effect: OpacityMask {
            maskSource: Rectangle {
                width: buttonBackground.width
                height: buttonBackground.height
                radius: root.buttonEffectiveRadius
            }
        }

        Item {
            id: ripple
            readonly property bool flat: Appearance.reduceMotion // the whole button at once, nothing spreads
            width: ripple.flat ? buttonBackground.width : ripple.implicitWidth
            height: ripple.flat ? buttonBackground.height : ripple.implicitHeight
            opacity: 0
            visible: width > 0 && height > 0

            property real implicitWidth: 0
            property real implicitHeight: 0

            RadialGradient {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0; color: root.rippleColor }
                    GradientStop { position: 0.3; color: root.rippleColor }
                    GradientStop { position: 0.5; color: ripple.flat ? root.rippleColor : Qt.rgba(root.rippleColor.r, root.rippleColor.g, root.rippleColor.b, 0) }
                }
            }

            transform: Translate {
                x: ripple.flat ? 0 : -ripple.width / 2
                y: ripple.flat ? 0 : -ripple.height / 2
            }
        }

        FocusRing { // keyboard focus only (visualFocus)
            show: root.visualFocus
            baseRadius: root.buttonEffectiveRadius
        }
    }

    contentItem: StyledText {
        text: root.buttonText
    }
}
