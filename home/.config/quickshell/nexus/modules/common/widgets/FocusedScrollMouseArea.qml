import QtQuick
import qs.modules.common.functions

MouseArea { // Right side | scroll to change volume
    id: root

    signal scrollUp(delta: int)
    signal scrollDown(delta: int)
    signal movedAway()

    property bool hovered: false
    property real lastScrollX: 0
    property real lastScrollY: 0
    property bool trackingScroll: false
    property real moveThreshold: 20

    acceptedButtons: Qt.LeftButton
    hoverEnabled: true

    onEntered: {
        root.hovered = true;
    }

    onExited: {
        root.hovered = false;
        root.trackingScroll = false;
    }

    // (same accumulation as the workspace dots, P1-L2-05 / noctalia wheelAccumulatedDelta): one step
    // per wheel notch (120) or per ~50 units of touchpad travel. Every touchpad event used to be a full step,
    // so one two-finger swipe over the bar moved the volume / brightness by 40-80 %.
    property real wheelAcc: 0
    Timer { id: accReset; interval: 400; onTriggered: root.wheelAcc = 0 } // a pause starts a fresh gesture
    onWheel: event => {
        // NexusOS: shared rule, see functions/ScrollUtils.qml
        const touchpad = event.pixelDelta.y !== 0 || event.pixelDelta.x !== 0;
        const step = touchpad ? 50 : 120;
        const dy = ScrollUtils.valueDelta(event);
        if (root.wheelAcc !== 0 && Math.sign(dy) !== Math.sign(root.wheelAcc)) root.wheelAcc = 0; // direction flip
        root.wheelAcc += dy;
        accReset.restart();
        while (Math.abs(root.wheelAcc) >= step) {
            if (root.wheelAcc < 0) { root.scrollDown(-step); root.wheelAcc += step; }
            else { root.scrollUp(step); root.wheelAcc -= step; }
        }
        // Store the mouse position and start tracking
        root.lastScrollX = event.x;
        root.lastScrollY = event.y;
        root.trackingScroll = true;
    }

    onPositionChanged: mouse => {
        if (root.trackingScroll) {
            const dx = mouse.x - root.lastScrollX;
            const dy = mouse.y - root.lastScrollY;
            if (Math.sqrt(dx * dx + dy * dy) > root.moveThreshold) {
                root.movedAway();
                root.trackingScroll = false;
            }
        }
    }

    onContainsMouseChanged: {
        if (!root.containsMouse && root.trackingScroll) {
            root.movedAway();
            root.trackingScroll = false;
        }
    }
}
