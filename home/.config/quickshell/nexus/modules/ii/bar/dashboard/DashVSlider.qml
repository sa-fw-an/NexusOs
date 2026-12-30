import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import qs.modules.common.motion
import qs.modules.common.widgets.states
import qs.modules.ii.background.widgets.place
import QtQuick

// Tall pill slider (volume / brightness / mic), clock family: a primaryContainer fill rising from the
// bottom, ridden by a primary cookie thumb that carries the icon. Name and value sit underneath.
// Tap the thumb without dragging (or the label) to mute, where that applies.
Item {
    id: root
    property real value: 0
    property string icon: "volume_up"
    property string label: ""
    property bool muted: false
    property bool mutable: false
    signal moved(real v)
    signal iconClicked()
    implicitWidth: Appearance.room(48)
    implicitHeight: 150

    readonly property real shown: Math.max(0, Math.min(1, mouse.dragging ? mouse.drag : root.value))
    readonly property real thumb: 34
    // thumb centre travels from the bottom (value 0) to the top (value 1), staying inside the track
    readonly property real thumbY: (root.height - root.thumb) * (1 - root.shown)

    Rectangle {
        id: track
        anchors.fill: parent
        radius: Math.min(width / 2, Appearance.rounding.full) // square in the sharp styles (Ink, Terminal, Pixel)
        color: Appearance.colors.colTrack // track, as StyledSlider
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: root.height - root.thumbY
            radius: track.radius
            color: root.muted ? Appearance.colors.colOutlineVariant : ColorUtils.mix(Appearance.colors.colPrimary, Appearance.colors.colPrimaryContainer, 0.5) // a mid tone: clearly apart from the track and the primary thumb, dark or light
            Behavior on height { enabled: !mouse.dragging; Anim { type: Anim.StandardSmall } }
        }
    }
    Item {
        id: thumbItem
        x: (root.width - root.thumb) / 2
        y: root.thumbY
        width: root.thumb
        height: root.thumb
        Behavior on y { enabled: !mouse.dragging; Anim { type: Anim.StandardSmall } }
        MaterialShape {
            anchors.fill: parent
            implicitSize: root.thumb
            shape: mouse.pressed ? MaterialShape.Shape.Cookie9Sided : MaterialShape.Shape.Cookie7Sided
            color: root.muted ? Appearance.colors.colOutline : Appearance.colors.colPrimary
        }
        MaterialSymbol {
            anchors.centerIn: parent
            text: root.icon
            fill: 1
            iconSize: 18
            color: Appearance.colors.colOnPrimary
        }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton // right: gives a drag up
        property real drag: 0
        readonly property bool dragging: hand.active
        property bool moved: false
        property real before: 0
        property real grip: 0 // where on the knob it was taken, so that it does not jump under the pointer
        function at(y) { return Math.max(0, Math.min(1, 1 - (y - root.thumb / 2) / (height - root.thumb))); }
        onPressed: ev => {
            if (pressedButtons !== ev.button) return;
            moved = false; before = root.value; drag = root.value;
            const off = ev.y - (root.thumbY + root.thumb / 2);
            grip = Math.abs(off) <= root.thumb / 2 ? off : 0;
        }
        Grab {
            id: hand
            area: mouse
            space: root
            along: Qt.Vertical
            threshold: 4
            onStarted: mouse.moved = true
            onMoved: { mouse.drag = mouse.at(py - mouse.grip); root.moved(mouse.drag); }
            onCancelled: root.moved(mouse.before)
        }
        onClicked: ev => {
            if (moved || hand.swallow || ev.button !== Qt.LeftButton) return;
            const onThumb = ev.y >= root.thumbY && ev.y <= root.thumbY + root.thumb;
            if (onThumb && root.mutable) root.iconClicked();
            else root.moved(at(ev.y));
        }
        // 5 % per wheel notch (120); a touchpad sends many small deltas, so they are added up. Same accumulator as
        // the bar workspaces.
        property real wheelAcc: 0
        onWheel: wheel => {
            if (ScrollUtils.inPage(root)) { wheel.accepted = false; return; }
            mouse.wheelAcc += ScrollUtils.valueDelta(wheel); // up = more, as in the bar
            const steps = Math.trunc(mouse.wheelAcc / 120);
            if (steps === 0) return;
            mouse.wheelAcc -= steps * 120;
            root.moved(Math.max(0, Math.min(1, root.value + 0.05 * steps)));
        }
    }
    // keyboard (GNOME / macOS sliders): Tab reaches it, Up / Down (or Right / Left) step 5 %,
    // Page Up / Down 10 %, Home / End min / max, M (or Space / Enter) mutes where that applies
    activeFocusOnTab: true
    Accessible.role: Accessible.Slider
    Accessible.name: `${root.label} ${Math.round(root.shown * 100)}%`
    Accessible.onIncreaseAction: root.moved(Math.min(1, root.value + 0.05))
    Accessible.onDecreaseAction: root.moved(Math.max(0, root.value - 0.05))
    Keys.onPressed: event => {
        const k = event.key;
        if (event.modifiers & Qt.ControlModifier) return; // Ctrl+Page Up / Down turn the pages of the Dashboard
        let v = -1;
        if (k === Qt.Key_Up || k === Qt.Key_Right) v = root.value + 0.05;
        else if (k === Qt.Key_Down || k === Qt.Key_Left) v = root.value - 0.05;
        else if (k === Qt.Key_PageUp) v = root.value + 0.1;
        else if (k === Qt.Key_PageDown) v = root.value - 0.1;
        else if (k === Qt.Key_Home) v = 0;
        else if (k === Qt.Key_End) v = 1;
        else if (root.mutable && (k === Qt.Key_M || k === Qt.Key_Space || k === Qt.Key_Return || k === Qt.Key_Enter)) { root.iconClicked(); event.accepted = true; return; }
        else return;
        root.moved(Math.max(0, Math.min(1, v)));
        event.accepted = true;
    }
    FocusRing { show: root.activeFocus; baseRadius: root.width / 2 }
    // name and value on two lines ("Volume · 100Light · 100" ran together across three sliders)
    Column {
        id: labelCol
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.top: parent.bottom
        anchors.topMargin: Appearance.spacing.s
        visible: root.label !== ""
        spacing: 0
        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.muted ? Translation.tr("Muted") : `${Math.round(root.shown * 100)}%` // the unit, as the Media tab and Settings
            color: root.muted ? Appearance.colors.colError : Appearance.colors.colOnSurface
            font.pixelSize: Appearance.font.pixelSize.smallie
            font.variableAxes: Appearance.font.variableAxes.title
        }
        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: root.label
            color: Appearance.colors.colOnSurfaceVariant
            font.pixelSize: Appearance.font.pixelSize.smaller
        }
    }
    MouseArea { anchors.fill: labelCol; anchors.margins: -4; visible: labelCol.visible; enabled: root.mutable; cursorShape: Qt.PointingHandCursor; onClicked: root.iconClicked() }
}
