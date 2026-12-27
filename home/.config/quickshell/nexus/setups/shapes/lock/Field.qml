import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.common.widgets.shake
import qs.modules.ii.lock

// The pill for the password: the finger or a padlock, the marks, and a key that turns into an arrow
Rectangle {
    id: root
    required property LockState lock
    property real unit: 1
    readonly property bool bad: root.lock.alarm || root.lock.wrong
    function u(v: real): int { return Math.round(v * root.unit); }
    width: u(420)
    height: u(66)
    radius: height / 2
    color: Appearance.colors.colLayer0Base
    border { width: root.bad ? 2 : 0; color: Appearance.colors.colError }
    transform: Translate { id: aside }
    Shake { id: no; target: aside }
    Connections { target: root.lock; function onRefused() { no.play(); } function onFingerRefused() { finger.item?.fail(); } }

    Item {
        id: sign
        width: parent.height; height: width
        Loader {
            id: finger
            anchors.centerIn: parent
            active: root.lock.finger !== "" && !root.lock.busy
            sourceComponent: FingerprintIndicator { size: root.u(46); iconSize: root.u(28); animate: !root.lock.still; fpState: root.lock.finger === "failed" ? "scanning" : root.lock.finger }
        }
        MaterialSymbol { anchors.centerIn: parent; visible: root.lock.finger === "" && !root.lock.busy; text: "lock"; fill: 1; iconSize: root.u(26); color: Appearance.colors.colPrimary }
        MaterialLoadingIndicator { anchors.centerIn: parent; visible: root.lock.busy; loading: visible; implicitSize: root.u(46) }
    }
    StyledText {
        anchors { left: sign.right; right: go.left; verticalCenter: parent.verticalCenter }
        horizontalAlignment: Text.AlignHCenter
        visible: root.lock.length === 0 || root.lock.busy
        text: root.lock.busy ? Translation.tr("Checking…") : root.lock.prompt
        elide: Text.ElideRight
        color: root.bad ? Appearance.colors.colError : Appearance.colors.colOnLayer1
        font { pixelSize: root.u(17); weight: Font.Medium }
    }
    LockDots {
        anchors { left: sign.right; right: go.left; top: parent.top; bottom: parent.bottom }
        length: root.lock.busy ? 0 : root.lock.length
        spacing: root.u(5)
        dot: MaterialShape { // every character another shape
            id: mark
            readonly property var kinds: [MaterialShape.Shape.Clover4Leaf, MaterialShape.Shape.Sunny, MaterialShape.Shape.Pentagon, MaterialShape.Shape.Cookie4Sided, MaterialShape.Shape.Gem, MaterialShape.Shape.SoftBurst, MaterialShape.Shape.Ghostish, MaterialShape.Shape.Cookie9Sided]
            readonly property int place: parent?.place ?? 0
            implicitSize: root.u(24)
            shape: kinds[place * 3 % kinds.length]
            color: [Appearance.colors.colPrimary, Appearance.colors.colTertiary, Appearance.colors.colSecondary][place % 3]
            ParallelAnimation {
                running: true
                Anim { target: mark; property: "scale"; from: 0; to: 1; type: Anim.FastSpatial }
                Anim { target: mark; property: "rotation"; from: -90; to: 0; type: Anim.DefaultSpatial }
            }
        }
    }
    Item {
        id: go
        anchors.right: parent.right
        width: parent.height; height: width
        readonly property bool ready: root.lock.length > 0
        MaterialShape {
            anchors.centerIn: parent
            implicitSize: root.u(50)
            shape: go.ready ? MaterialShape.Shape.Cookie9Sided : MaterialShape.Shape.Circle
            color: go.ready ? Appearance.colors.colPrimary : Appearance.colors.colSecondaryContainer
            rotation: area.containsMouse ? 40 : 0
            scale: area.pressed ? 0.88 : 1
            Behavior on rotation { Anim { type: Anim.DefaultSpatial } }
            Behavior on scale { Anim { type: Anim.FastSpatial } }
        }
        MaterialSymbol { anchors.centerIn: parent; text: root.lock.leaving ? "check" : "arrow_forward"; iconSize: root.u(26); color: go.ready ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer }
        MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: root.lock.submit() }
        Accessible.role: Accessible.Button
        Accessible.name: Translation.tr("Unlock")
        Accessible.onPressAction: root.lock.submit()
    }
}
