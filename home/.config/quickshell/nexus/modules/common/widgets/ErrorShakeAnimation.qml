pragma ComponentBehavior: Bound
import qs.modules.common.motion
import QtQuick
import QtQuick.Layouts

SequentialAnimation {
    id: root

    required property Item target
    property real distance: 30

    Anim { target: root.target; property: "Layout.leftMargin"; to: -root.distance; type: Anim.StandardSmall; baseDuration: 50 }
    Anim { target: root.target; property: "Layout.leftMargin"; to: root.distance; type: Anim.StandardSmall; baseDuration: 50 }
    Anim { target: root.target; property: "Layout.leftMargin"; to: -root.distance / 2; type: Anim.StandardSmall; baseDuration: 40 }
    Anim { target: root.target; property: "Layout.leftMargin"; to: root.distance / 2; type: Anim.StandardSmall; baseDuration: 40 }
    Anim { target: root.target; property: "Layout.leftMargin"; to: 0; type: Anim.StandardSmall; baseDuration: 30 }
}
