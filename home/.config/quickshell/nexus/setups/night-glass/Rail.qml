import QtQuick
import qs.modules.common.functions
import qs.modules.common.motion

// A level on a thin line, set by a press, a drag or the wheel.
Item {
    id: root
    property real value: 0
    property real thick: 5
    property string name: ""
    signal moved(real v)
    signal dropped(real v)
    implicitHeight: 24
    opacity: enabled ? 1 : 0.4
    readonly property real at: Math.max(0, Math.min(1, area.pressed ? area.pulled : value))
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width; height: root.thick; radius: height / 2
        color: Look.fillHover
        Rectangle { width: Math.max(height, parent.width * root.at); height: parent.height; radius: height / 2; color: Look.ink; Behavior on width { enabled: !area.pressed; Anim { type: Anim.FastSpatial } } }
    }
    Rectangle {
        visible: root.enabled
        x: (parent.width - width) * root.at
        anchors.verticalCenter: parent.verticalCenter
        width: area.containsMouse || area.pressed ? 16 : 12; height: width; radius: width / 2
        color: Look.ink
        Behavior on width { Anim { type: Anim.FastSpatial } }
    }
    MouseArea {
        id: area
        property real pulled: 0
        anchors.fill: parent
        hoverEnabled: true
        preventStealing: true
        cursorShape: Qt.PointingHandCursor
        function read(x) { pulled = Math.max(0, Math.min(1, x / width)); root.moved(pulled); }
        onPressed: mouse => read(mouse.x)
        onPositionChanged: mouse => { if (pressed) read(mouse.x); }
        onReleased: root.dropped(pulled)
        onWheel: event => {
            const n = ScrollUtils.amounts(root, event);
            if (n === 0) return;
            const v = Math.max(0, Math.min(Math.max(1, root.value), root.value + 0.05 * n));
            root.moved(v);
            root.dropped(v);
        }
    }
    Accessible.role: Accessible.Slider
    Accessible.name: root.name
}
