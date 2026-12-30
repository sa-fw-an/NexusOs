import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.modules.common
import qs.modules.common.functions

Rectangle {
    id: root

    property bool show: false
    default property alias contentData: contentColumn.data
    property real backgroundHeight: dialogBackground.implicitHeight
    readonly property real shownHeight: Math.min(root.backgroundHeight, root.height - Appearance.spacing.s * 2) // a low screen
    property real backgroundWidth: 350
    property real backgroundAnimationMovementDistance: Appearance.reduceMotion ? 0 : 60
    
    signal dismiss()
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_Escape) {
            root.dismiss();
            event.accepted = true;
        }
    }

    // The focus stays inside while it is open, and goes back to where it was afterwards
    property Item before: null
    readonly property Item focused: root.Window.activeFocusItem
    function holds(item: Item, box: Item): bool {
        for (let at = item; at; at = at.parent) if (at === box) return true;
        return false;
    }
    function keepIn(): void { // Tab went on to the panel behind (a menu of the dialog lies in the window's overlay, not there)
        const now = root.Window.activeFocusItem;
        if (root.show && now && !root.holds(now, root) && root.holds(now, root.parent?.parent ?? null))
            root.nextItemInFocusChain(true).forceActiveFocus(Qt.TabFocusReason);
    }
    onFocusedChanged: Qt.callLater(root.keepIn)
    Accessible.role: Accessible.Dialog

    color: root.show ? Appearance.colors.colScrim : ColorUtils.transparentize(Appearance.colors.colScrim)
    Behavior on color {
        animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
    }
    visible: dialogBackground.implicitHeight > 0

    onShowChanged: {
        if (root.show) root.before = root.focused;
        else if (root.focused && root.holds(root.focused, root)) root.before?.forceActiveFocus(Qt.PopupFocusReason);
        dialogBackgroundHeightAnimation.easing.bezierCurve = (show ? Appearance.animationCurves.emphasizedDecel : Appearance.animationCurves.emphasizedAccel)
        dialogBackground.implicitHeight = show ? shownHeight : 0
    }
    onShownHeightChanged: if (root.show && root.height > 0) dialogBackground.implicitHeight = root.shownHeight

    radius: Appearance.rounding.screenRounding - Appearance.sizes.hyprlandGapsOut + 1

    MouseArea { // Clicking outside the dialog should dismiss
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        hoverEnabled: true
        onPressed: root.dismiss()
    }

    Rectangle {
        id: dialogBackground
        anchors.horizontalCenter: parent.horizontalCenter
        radius: Appearance.rounding.large
        color: Appearance.m3colors.m3surfaceContainerHigh // Use opaque version of layer3
        
        property real targetY: root.height / 2 - root.shownHeight / 2
        y: root.show ? targetY : (targetY - root.backgroundAnimationMovementDistance)
        implicitWidth: root.backgroundWidth
        implicitHeight: contentColumn.implicitHeight + dialogBackground.radius * 2
        Behavior on implicitHeight {
            NumberAnimation {
                id: dialogBackgroundHeightAnimation
                duration: Appearance.animation.elementMoveFast.duration
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Appearance.animationCurves.emphasizedDecel
            }
        }
        Behavior on y {
            NumberAnimation {
                duration: dialogBackgroundHeightAnimation.duration
                easing.type: dialogBackgroundHeightAnimation.easing.type
                easing.bezierCurve: dialogBackgroundHeightAnimation.easing.bezierCurve
            }
        }

        MouseArea { // So clicking inside the dialog won't dismiss
            anchors.fill: parent
            acceptedButtons: Qt.AllButtons
            hoverEnabled: true
        }

        ColumnLayout {
            id: contentColumn
            anchors {
                fill: parent
                margins: dialogBackground.radius
            }
            spacing: Appearance.spacing.l
            opacity: root.show ? 1 : 0
            Behavior on opacity {
                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
            }

        }
    }
}
