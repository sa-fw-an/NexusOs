import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

/**
 * Material 3 button with expressive bounciness. 
 * See https://m3.material.io/components/button-groups/overview
 */
Button {
    id: root
    Accessible.name: root.text || root.buttonText || Spoken.words(root.contentItem) || root.spokenTip
    // "On" in words: Qt writes its own `checked` over ours, and that is always off here
    Accessible.description: Spoken.join(root.toggled ? Translation.tr("On") : "", root.spokenTip !== Accessible.name ? root.spokenTip : "")
    property string spokenTip: "" // of the tooltip in it, which tells it here
    property bool toggled
    property string buttonText
    property real buttonRadius: Appearance?.rounding?.small ?? 8
    property real buttonRadiusPressed: Appearance?.rounding?.small ?? 6
    property var downAction // When left clicking (down)
    property var releaseAction // When the left press ends, wherever and however. What a click does belongs in onClicked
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
    property bool bounce: true
    property real baseWidth: contentItem.implicitWidth + horizontalPadding * 2
    property real baseHeight: contentItem.implicitHeight + verticalPadding * 2
    property bool enableImplicitWidthAnimation: true
    property bool enableImplicitHeightAnimation: true
    property real clickedWidth: baseWidth + (isAtSide ? 10 : 20)
    property real clickedHeight: baseHeight
    property var parentGroup: root.parent
    property int indexInParent: parentGroup?.children.indexOf(root) ?? -1
    property int clickIndex: parentGroup?.clickIndex ?? -1
    property bool isAtSide: indexInParent === 0 || indexInParent === (parentGroup?.childrenCount - 1)

    Layout.fillWidth: (clickIndex - 1 <= indexInParent && indexInParent <= clickIndex + 1)
    Layout.fillHeight: (clickIndex - 1 <= indexInParent && indexInParent <= clickIndex + 1)
    implicitWidth: (root.down && bounce) ? clickedWidth : baseWidth
    implicitHeight: (root.down && bounce) ? clickedHeight : baseHeight

    property color colBackground: ColorUtils.transparentize(colBackgroundHover, 1) || "transparent"
    property color colBackgroundHover: Appearance?.colors.colLayer1Hover ?? "#E5DFED"
    property color colBackgroundActive: Appearance?.colors.colLayer1Active ?? "#D6CEE2"
    property color colBackgroundToggled: Appearance?.colors.colPrimary ?? "#65558F"
    property color colBackgroundToggledHover: Appearance?.colors.colPrimaryHover ?? "#77699C"
    property color colBackgroundToggledActive: Appearance?.colors.colPrimaryActive ?? "#D6CEE2"

    property real radius: root.down ? root.buttonRadiusPressed : root.buttonRadius
    property real leftRadius: root.down ? root.buttonRadiusPressed : root.buttonRadius
    property real rightRadius: root.down ? root.buttonRadiusPressed : root.buttonRadius
    property color color: root.enabled ? (root.toggled ? 
        (root.down ? colBackgroundToggledActive : 
            root.hovered ? colBackgroundToggledHover : 
            colBackgroundToggled) :
        (root.down ? ColorUtils.over(colBackground, colBackgroundActive) : 
            root.hovered ? ColorUtils.over(colBackground, colBackgroundHover) : 
            colBackground)) : colBackground

    onDownChanged: {
        if (root.down) {
            if (root.parent.clickIndex !== undefined) {
                root.parent.clickIndex = parent.children.indexOf(root)
            }
        }
    }

    Behavior on implicitWidth {
        enabled: root.enableImplicitWidthAnimation
        animation: Appearance.animation.clickBounce.numberAnimation.createObject(this)
    }

    Behavior on implicitHeight {
        enabled: root.enableImplicitHeightAnimation
        animation: Appearance.animation.clickBounce.numberAnimation.createObject(this)
    }

    Behavior on leftRadius {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }
    Behavior on rightRadius {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }

    property alias mouseArea: buttonMouseArea
    MouseArea {
        id: buttonMouseArea
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
        property bool held: false // the long press has done its part
        onContainsMouseChanged: if ((pressedButtons & Qt.LeftButton) && !held) root.down = containsMouse // moving away takes the press back
        onPressed: (event) => { 
            if(event.button === Qt.RightButton) {
                if (root.altAction) root.altAction();
                return;
            }
            if(event.button === Qt.MiddleButton) {
                if (root.middleClickAction) root.middleClickAction();
                return;
            }
            held = false
            root.down = true
            if (root.downAction) root.downAction();
        }
        onReleased: (event) => {
            if (event.button != Qt.LeftButton) return;
            root.down = false
            if (root.releaseAction) root.releaseAction();
        }
        onClicked: (event) => {
            if (event.button != Qt.LeftButton) return;
            root.click()
        }
        onCanceled: () => { // canceled() has no argument
            root.down = false
            if (root.releaseAction) root.releaseAction();
        }

        onPressAndHold: (event) => {
            if (!root.altAction || event.button !== Qt.LeftButton) {
                event.accepted = false; // letting go is still a click
                return;
            }
            held = true;
            root.down = false;
            root.altAction();
        }
    }

    property bool tabbedTo: root.activeFocus && (focusReason === Qt.TabFocusReason || focusReason === Qt.BacktabFocusReason)
    background: Rectangle {
        id: buttonBackground
        topLeftRadius: root.leftRadius
        topRightRadius: root.rightRadius
        bottomLeftRadius: root.leftRadius
        bottomRightRadius: root.rightRadius
        implicitHeight: 50

        color: root.color
        Behavior on color {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        border.width: root.tabbedTo ? 2 : Appearance.highContrast ? 1 : 0
        border.color: root.tabbedTo ? Appearance.colors.colFocus : Appearance.colors.colOutline
    }

    contentItem: StyledText {
        text: root.buttonText
    }
}
