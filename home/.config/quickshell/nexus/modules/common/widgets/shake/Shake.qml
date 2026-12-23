import qs.modules.common
import qs.modules.common.motion
import QtQuick

// "No": about 6 px, 3 cycles, 300 ms, on the motion tokens. One shake for a refused finger, a refused
// password and a rejected touch while adding a finger. Nothing moves under Reduce motion.
//   Shake { id: no; target: aTranslate }   no.play()
SequentialAnimation {
    id: root
    required property var target
    function play() { if (!Appearance.reduceMotion) root.restart(); }
    Anim { target: root.target; property: "x"; to: -6; type: Anim.StandardSmall; baseDuration: 25 }
    Anim { target: root.target; property: "x"; to: 6; type: Anim.StandardSmall; baseDuration: 50 }
    Anim { target: root.target; property: "x"; to: -6; type: Anim.StandardSmall; baseDuration: 50 }
    Anim { target: root.target; property: "x"; to: 5; type: Anim.StandardSmall; baseDuration: 50 }
    Anim { target: root.target; property: "x"; to: -4; type: Anim.StandardSmall; baseDuration: 50 }
    Anim { target: root.target; property: "x"; to: 2; type: Anim.StandardSmall; baseDuration: 45 }
    Anim { target: root.target; property: "x"; to: 0; type: Anim.StandardSmall; baseDuration: 30 }
}
