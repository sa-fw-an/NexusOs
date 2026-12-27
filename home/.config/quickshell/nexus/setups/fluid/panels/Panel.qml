import qs.modules.common
import qs.modules.common.motion
import QtQuick

// Content on a shape that flows out of the frame. `offset`: 1 = inside the frame, 0 = out. The shape's stretch (`matrix`)
// carries the content along.
Item {
    id: root
    property bool open: false
    property real offset: root.open ? 0 : 1
    readonly property bool shown: root.offset < 1
    property matrix4x4 matrix
    transform: Matrix4x4 { matrix: root.matrix }
    visible: root.shown
    Behavior on offset { Anim { type: Anim.DefaultSpatial } }
}
