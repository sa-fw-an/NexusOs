import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts

RippleButton {
    id: root
    property var keyData
    property string key: keyData.label
    property string type: keyData.keytype
    property var keycode: keyData.keycode
    property string shape: keyData.shape
    property bool isShift: Ydotool.shiftKeys.includes(keycode)
    property bool isBackspace: (key.toLowerCase() == "backspace")
    property bool isEnter: (key.toLowerCase() == "enter" || key.toLowerCase() == "return")
    property real baseWidth: 45
    property real baseHeight: 45
    property var widthMultiplier: ({
        "normal": 1,
        "fn": 1,
        "tab": 1.6,
        "caps": 1.9,
        "shift": 2.5,
        "control": 1.3
    })
    property var heightMultiplier: ({
        "normal": 1,
        "fn": 0.7,
        "tab": 1,
        "caps": 1,
        "shift": 1,
        "control": 1
    })
    readonly property bool isCaps: type === "caps"
    readonly property bool isSticky: type === "modkey" && !isShift // Ctrl, Alt: a tap holds, the next one lets go
    property bool heldBefore: false
    toggled: isCaps ? Ydotool.shiftMode === 2 : isShift ? Ydotool.shiftMode : isSticky && Ydotool.held.includes(keycode)

    enabled: shape != "empty"
    Accessible.name: isBackspace || isEnter ? key : keyText.text // those two show a sign
    colBackground: shape == "empty" ? ColorUtils.transparentize(Appearance.colors.colLayer1) : Appearance.colors.colSurfaceContainerHighest
    buttonRadius: Appearance.rounding.small
    implicitWidth: baseWidth * widthMultiplier[shape] || baseWidth
    implicitHeight: baseHeight * heightMultiplier[shape] || baseHeight
    Layout.fillWidth: shape == "space" || shape == "expand"

    Connections {
        target: Ydotool
        enabled: isShift
        function onShiftModeChanged() {
            if (Ydotool.shiftMode == 0) {
                capsLockTimer.hasStarted = false;
            }
        }
    }

    Timer {
        id: capsLockTimer
        property bool hasStarted: false
        property bool canCaps: false
        interval: 500 // two taps of a real hand: 1 in 7 is slower than 300 ms (typical)
        function startWaiting() {
            hasStarted = true;
            canCaps = true;
            restart(); // it may still run from the tap before
        }
        onTriggered: {
            canCaps = false;
        }
    }

    Rectangle { // the edge of the key: its fill alone is nearly the colour of the board
        anchors.fill: parent
        visible: root.shape !== "empty" && !root.toggled
        color: "transparent"
        radius: root.buttonEffectiveRadius
        border.width: 1
        border.color: Appearance.colors.colOutline
    }

    Component.onDestruction: if (type === "normal" && Ydotool.held.includes(keycode)) Ydotool.release(keycode) // another layout while it is down

    downAction: () => {
        if (isCaps) { // as pressing Shift twice
            if (Ydotool.shiftMode === 2) Ydotool.releaseShiftKeys();
            else Ydotool.lockShift();
            return;
        }
        if (isSticky) {
            heldBefore = Ydotool.held.includes(keycode);
            if (!heldBefore) Ydotool.press(keycode);
            return;
        }
        Ydotool.press(root.keycode, root.type === "normal" && Ydotool.shiftMode === 2);
        if (isShift && Ydotool.shiftMode == 0) Ydotool.shiftMode = 1;
    }
    releaseAction: () => {
        if (isCaps) return;
        if (isSticky) {
            if (heldBefore) Ydotool.release(keycode);
            heldBefore = false;
            return;
        }
        if (root.type == "normal") {
            Ydotool.release(root.keycode);
            if (Ydotool.shiftMode == 1) {
                Ydotool.releaseShiftKeys()
            }
        } else if (isShift) {
            if (Ydotool.shiftMode == 1) {
                if (!capsLockTimer.hasStarted) {
                    capsLockTimer.startWaiting();
                } else {
                    if (capsLockTimer.canCaps) {
                        Ydotool.lockShift(); // Caps lock mode
                    } else {
                        Ydotool.releaseShiftKeys()
                    }
                }
            } else if (Ydotool.shiftMode == 2) {
                Ydotool.releaseShiftKeys();
            }
        }
    }

    contentItem: StyledText {
        id: keyText
        anchors.fill: parent
        font.family: (isBackspace || isEnter) ? Appearance.font.family.iconMaterial : Appearance.font.family.main
        font.pixelSize: root.shape == "fn" ? Appearance.font.pixelSize.small : 
            (isBackspace || isEnter) ? Appearance.font.pixelSize.huge :
            Appearance.font.pixelSize.large
        horizontalAlignment: Text.AlignHCenter
        color: root.toggled ? Appearance.m3colors.m3onPrimary : Appearance.colors.colOnLayer1
        text: root.isBackspace ? "backspace" : root.isEnter ? "subdirectory_arrow_left" :
            Ydotool.shiftMode == 2 ? (root.keyData.labelCaps || root.keyData.labelShift || root.keyData.label) :
            Ydotool.shiftMode == 1 ? (root.keyData.labelShift || root.keyData.label) : 
            root.keyData.label
    }
}
