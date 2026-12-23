import QtQuick
import qs.modules.common

// One app's or device's volume (Dashboard > Media): click, drag or wheel.
Rectangle {
    id: bar
    property var audio: null
    implicitHeight: 8
    radius: 4
    color: Appearance.colors.colSecondaryContainer
    Rectangle {
        height: parent.height
        radius: 4
        width: Math.max(8, parent.width * Math.min(1, bar.audio?.volume ?? 0))
        color: Appearance.colors.colPrimary
    }
    MouseArea {
        anchors.fill: parent
        anchors.topMargin: -6
        anchors.bottomMargin: -6
        cursorShape: Qt.PointingHandCursor
        function setAt(x) { if (bar.audio) bar.audio.volume = Math.max(0, Math.min(1, x / bar.width)); }
        onPressed: ev => setAt(ev.x)
        onPositionChanged: ev => { if (pressed) setAt(ev.x); }
        // the wheel nudges it 5 % a notch, like the bar's volume
        property real wheelAcc: 0 // per 120 notch, so a touchpad doesn't jump (DashVSlider)
        onWheel: ev => {
            const a = bar.audio;
            if (!a) return;
            wheelAcc += ev.angleDelta.y;
            const steps = Math.trunc(wheelAcc / 120);
            if (steps === 0) return;
            wheelAcc -= steps * 120;
            a.volume = Math.max(0, Math.min(1, a.volume + 0.05 * steps));
        }
    }
}
