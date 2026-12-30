// From impasto (github.com/andreumassanet/impasto), components/CardLevel.qml. GPL-3.0.
import QtQuick
import qs.modules.common.widgets.states
import qs.modules.common.functions
import "../theme"
import "../components"

// A bar that is dragged, clicked or scrolled. `value` and what it reports run from 0 to 1.
Item {
    id: root

    property string name: ""
    property real value: 0
    property color fill: Theme.accent
    property real thickness: 6
    property bool live: true
    property real held: -1 // where the pointer has it while it is being dragged
    readonly property real shown: root.held >= 0 ? root.held : root.value

    signal moved(real value)
    signal released(real value)

    implicitHeight: 22

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: root.thickness
        radius: height / 2
        color: Theme.border

        Rectangle {
            width: Math.max(root.shown > 0 ? height : 0, parent.width * Math.min(1, root.shown))
            height: parent.height
            radius: height / 2
            color: root.fill
        }
    }
    Rectangle {
        x: Math.max(0, Math.min(1, root.shown)) * (root.width - width)
        anchors.verticalCenter: parent.verticalCenter
        width: 12
        height: 12
        radius: 6
        color: Theme.text
        opacity: root.live && (mouse.containsMouse || mouse.pressed) ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.durationFast } }
    }
    function set(value: real): void { root.moved(value); root.released(value) }
    activeFocusOnTab: root.live
    Accessible.role: Accessible.Slider
    Accessible.name: root.name
    Keys.onLeftPressed: root.set(Math.max(0, root.value - 0.05))
    Keys.onRightPressed: root.set(Math.max(root.value, Math.min(1, root.value + 0.05)))
    FocusRing { show: root.activeFocus }
    MouseArea {
        id: mouse
        function at(event): real { return Math.max(0, Math.min(1, event.x / width)) }
        function full(): real { return root.held >= 1 ? Math.max(1, root.value) : root.held } // its end does not turn a louder one (over 100 %) down
        anchors.fill: parent
        hoverEnabled: true
        enabled: root.live
        cursorShape: Qt.PointingHandCursor
        onPressed: event => { root.held = at(event); root.moved(full()) }
        onPositionChanged: event => { if (pressed) { root.held = at(event); root.moved(full()) } }
        onReleased: { root.released(full()); root.held = -1 }
        onCanceled: root.held = -1
        onWheel: event => {
            const n = ScrollUtils.amounts(root, event);
            if (n === 0) return;
            const v = Math.max(0, Math.min(Math.max(1, root.value), root.value + 0.05 * n));
            root.moved(v);
            root.released(v);
        }
    }
}
