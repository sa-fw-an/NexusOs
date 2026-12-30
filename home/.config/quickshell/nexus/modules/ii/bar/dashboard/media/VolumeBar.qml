import QtQuick
import qs.modules.common
import qs.modules.common.widgets.states
import qs.services
import qs.modules.common.functions
import qs.modules.ii.background.widgets.place

// One app's or device's volume (Dashboard > Media): click, drag or wheel.
Rectangle {
    id: bar
    property var audio: null
    property string label: ""
    activeFocusOnTab: true // the arrows step 5 %, Page Up / Down 10 %, Home / End (as DashVSlider)
    Accessible.role: Accessible.Slider
    Accessible.name: `${bar.label} ${Math.round((bar.audio?.volume ?? 0) * 100)}%`
    Accessible.onIncreaseAction: bar.step(0.05)
    Accessible.onDecreaseAction: bar.step(-0.05)
    FocusRing { show: bar.activeFocus }
    function step(by) {
        if (!bar.audio) return;
        if (by > 0) Audio.slide(bar.audio, Math.min(1, bar.audio.volume + by));
        else Audio.setLevel(bar.audio, Math.max(0, bar.audio.volume + by)); // slide() would leave one over 100 % where it is
    }
    Keys.onPressed: event => {
        const by = { [Qt.Key_Up]: 0.05, [Qt.Key_Right]: 0.05, [Qt.Key_Down]: -0.05, [Qt.Key_Left]: -0.05, [Qt.Key_PageUp]: 0.1, [Qt.Key_PageDown]: -0.1, [Qt.Key_Home]: -2, [Qt.Key_End]: 2 }[event.key];
        if (!by || (event.modifiers & Qt.ControlModifier)) return; // Ctrl+Page Up / Down turn the pages of the Dashboard
        bar.step(by);
        event.accepted = true;
    }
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
        function setAt(x) { Audio.slide(bar.audio, Math.max(0, Math.min(1, x / bar.width))); }
        property real before: 0
        property bool wasMuted: false
        onPressed: ev => { if (pressedButtons !== Qt.LeftButton) return; before = bar.audio?.volume ?? 0; wasMuted = bar.audio?.muted ?? false; setAt(ev.x); }
        Grab {
            area: mouse
            space: bar
            threshold: 1
            onMoved: mouse.setAt(px)
            onCancelled: if (bar.audio) { bar.audio.volume = mouse.before; bar.audio.muted = mouse.wasMuted; }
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
            const to = Math.max(0, Math.min(1, a.volume + 0.05 * steps));
            if (steps > 0) Audio.slide(a, to); else a.volume = to;
        }
    }
}
