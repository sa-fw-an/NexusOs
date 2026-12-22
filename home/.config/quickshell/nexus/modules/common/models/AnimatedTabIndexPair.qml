import QtQuick
import qs.modules.common
import qs.modules.common.motion

// idx1 is the "leading" indicator position, idx2 is the "following" one
// The former animates faster than the latter, see the NumberAnimations below
// NexusOS motion port (caelestia-dots/shell modules/bar/components/workspaces/ActiveIndicator.qml): the leading
// edge moves on the M3 expressive spatial curve (a small spring overshoot), the trailing edge follows ~1.5x
// slower on emphasized decelerate, so the pill stretches and snaps back. Durations obey the motion scale.
QtObject {
    id: root
    required property int index

    property real idx1: index
    property real idx2: index
    property int idx1Duration: 200
    property int idx2Duration: 320

    Behavior on idx1 {
        Anim {
            baseDuration: root.idx1Duration
            type: Anim.DefaultSpatial
        }
    }
    Behavior on idx2 {
        Anim {
            baseDuration: root.idx2Duration
            type: Anim.EmphasizedDecel
        }
    }
}
