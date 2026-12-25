import QtQuick
import qs.modules.common
import qs.modules.common.functions
import qs.modules.ii.background.widgets.place

// One app's or device's volume (Dashboard > Media): click, drag or wheel.
Rectangle {
    id: bar
    property var audio: null
    implicitHeight: 8
    radius: 4
    color: Appearance.colors.colTrack
    Rectangle {
        height: parent.height
        radius: 4
        width: Math.max(8, parent.width * Math.min(1, bar.audio?.volume ?? 0))
        color: Appearance.colors.colPrimary
    }
    MouseArea {
        id: mouse
        acceptedButtons: Qt.LeftButton | Qt.RightButton // right: gives a drag up
        anchors.fill: parent
        anchors.topMargin: -6
        anchors.bottomMargin: -6
        cursorShape: Qt.PointingHandCursor
        function setAt(x) { if (bar.audio) bar.audio.volume = Math.max(0, Math.min(1, x / bar.width)); }
        property real before: 0
        onPressed: ev => { if (pressedButtons !== Qt.LeftButton) return; before = bar.audio?.volume ?? 0; setAt(ev.x); }
        Grab {
            area: mouse
            space: bar
            threshold: 1
            onMoved: mouse.setAt(px)
            onCancelled: if (bar.audio) bar.audio.volume = mouse.before
        }
        // the wheel nudges it 5 % a notch, like the bar's volume
        property real wheelAcc: 0 // per 120 notch, so a touchpad doesn't jump (DashVSlider)
        onWheel: ev => {
            if (ScrollUtils.inPage(bar)) { ev.accepted = false; return; } // the list of apps scrolls
            const a = bar.audio;
            if (!a) return;
            wheelAcc += ScrollUtils.valueDelta(ev); // up = more, as in the bar
            const steps = Math.trunc(wheelAcc / 120);
            if (steps === 0) return;
            wheelAcc -= steps * 120;
            a.volume = Math.max(0, Math.min(1, a.volume + 0.05 * steps));
        }
    }
}
