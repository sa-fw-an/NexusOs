import QtQuick
import QtQuick.Templates as T

// The rule of Grab.qml for a Slider, which has a grip of its own: Esc or a right click while it is dragged puts the
// value from before back, and the pointer has let go of the knob. Put one inside the slider: GiveUp { slider: root }
// No Quickshell types, so tests/tst_giveup.qml can run it offscreen.
Item {
    id: me
    required property T.Slider slider
    property bool on: false   // now: no animation of the value, please
    property bool put: false
    property bool off: false
    property real before: 0
    property real back: 0
    function giveUp() {
        if (!slider.pressed) return;
        // the old value first: some take what is shown when `pressed` ends (a seek bar). With live: false `value` never
        // left it and only the knob did, which follows a change of `value`: hence the hair's breadth beside it
        back = before + (before < slider.to ? 1 : -1) * (slider.to - slider.from) * 1e-6;
        on = true;       // first, by itself: an animation still allowed would take the first of the two values, and the knob would stay where it is
        put = true;
        back = before;
        off = true;      // lets go of the knob
        slider.moved();  // whoever listens takes the old value
        put = off = false; // `value` and `enabled` belong to their own bindings again
        on = false;
    }
    Connections { target: me.slider; function onPressedChanged() { if (me.slider.pressed) me.before = me.slider.value; } }
    Binding { target: me.slider; property: "value"; value: me.back; when: me.put }
    Binding { target: me.slider; property: "enabled"; value: false; when: me.off }
    WhileHeld { of: me.slider; on: me.slider.pressed; cursorShape: Qt.ClosedHandCursor; onGiveUp: me.giveUp() }
}
