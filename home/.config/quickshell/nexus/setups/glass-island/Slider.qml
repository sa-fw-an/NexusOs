// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/iris/components/IrisCapsuleSlider.qml): a capsule filled up to its value, with the icon inside.
import QtQuick
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.motion

Item {
    id: root
    required property Look look
    property string symbol: ""
    property real value: 0
    property string name: ""
    signal moved(real v)
    signal pressedIcon()
    implicitHeight: 32
    opacity: enabled ? 1 : 0.5
    function full(v: real): real { return v >= 1 ? Math.max(1, value) : v; } // its end does not turn a louder one (over 100 %) down
    readonly property real at: Math.max(0, Math.min(1, area.held ? area.pulled : value))
    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: root.look.fill
        clip: true
        Rectangle {
            height: parent.height
            radius: height / 2
            width: root.at <= 0 ? 0 : height + (parent.width - height) * root.at
            color: root.look.accent
            Behavior on width { enabled: !area.held; Anim { type: Anim.FastSpatial } }
        }
    }
    Symbol {
        x: 9
        anchors.verticalCenter: parent.verticalCenter
        look: root.look
        text: root.symbol
        size: 16
        fill: 1
        color: root.at > 0 ? root.look.overAccent : root.look.ink
    }
    MouseArea {
        id: area
        property bool held: false
        property real pulled: 0
        property real from: 0
        anchors.fill: parent
        preventStealing: true
        cursorShape: Qt.PointingHandCursor
        function read(x) { return Math.max(0, Math.min(1, (x - height / 2) / (width - height))); }
        onPressed: mouse => { from = mouse.x; }
        onPositionChanged: mouse => {
            if (!held && Math.abs(mouse.x - from) < 3) return;
            held = true;
            pulled = read(mouse.x);
            root.moved(root.full(pulled));
        }
        onReleased: mouse => {
            if (!held) { if (mouse.x < height) root.pressedIcon(); else root.moved(root.full(read(mouse.x))); }
            held = false;
        }
        onCanceled: held = false
        onWheel: event => {
            const n = ScrollUtils.amounts(root, event);
            if (n === 0) return;
            root.moved(Math.max(0, Math.min(Math.max(1, root.value), root.value + 0.05 * n)));
        }
    }
    Accessible.role: Accessible.Slider
    Accessible.name: root.name
}
