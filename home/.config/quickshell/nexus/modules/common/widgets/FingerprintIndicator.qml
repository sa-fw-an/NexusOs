import qs.modules.common.motion
import QtQuick
import QtQuick.Shapes
import qs.modules.common
import qs.modules.common.widgets

/**
 * NexusOS fingerprint status glyph (lock screen, Settings › Fingerprint test).
 * Fixed size, so state changes never move the layout.
 *   fpState: "idle" | "scanning" | "success" | "lockedOut"
 *   fail(): short shake + error tint (call on a rejected finger)
 *   animate: false = still (no ring sweep / breathing; the lock screen sets it after 20 s idle so a
 *            lock left up for hours doesn't redraw 60 times a second)
 */
Item {
    id: root

    property string fpState: "idle"
    property real size: 40
    property real iconSize: Math.round(size * 0.6)
    property real ringWidth: Math.max(2, Math.round(size / 20))
    property color colIcon: Appearance.colors.colOnSurfaceVariant
    property color colAccent: Appearance.colors.colPrimary
    property color colOnAccent: Appearance.colors.colOnPrimary
    property color colError: Appearance.colors.colError
    property int failHoldMs: 1400
    property bool animate: true

    readonly property bool scanning: fpState === "scanning"
    readonly property bool success: fpState === "success"
    readonly property bool lockedOut: fpState === "lockedOut"
    property bool failing: false

    implicitWidth: size
    implicitHeight: size

    function fail() {
        root.failing = true;
        failHold.restart();
        if (!Appearance.reduceMotion) shake.restart();
    }
    Timer {
        id: failHold
        interval: root.failHoldMs
        onTriggered: root.failing = false
    }
    onFpStateChanged: if (fpState === "success") root.failing = false

    Item {
        id: body
        anchors.fill: parent
        transform: Translate { id: shift }

        // Success disc (accent fill behind the check)
        Rectangle {
            anchors.centerIn: parent
            width: root.size - root.ringWidth * 2
            height: width
            radius: width / 2
            color: root.colAccent
            opacity: root.success ? 1 : 0
            scale: root.success ? 1 : 0.6
            Behavior on opacity { Anim { type: Anim.DefaultEffects } }
            Behavior on scale { Anim { type: Anim.FastSpatial } }
        }

        // Sweeping ring while the sensor listens
        Shape {
            id: ring
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            opacity: root.scanning && !root.failing ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { Anim { type: Anim.SlowEffects } }
            ShapePath {
                strokeColor: Qt.alpha(root.colAccent, 0.18)
                strokeWidth: root.ringWidth
                fillColor: "transparent"
                PathAngleArc {
                    centerX: root.size / 2; centerY: root.size / 2
                    radiusX: root.size / 2 - root.ringWidth / 2; radiusY: radiusX
                    startAngle: 0; sweepAngle: 360
                }
            }
            ShapePath {
                strokeColor: Qt.alpha(root.colAccent, 0.85)
                strokeWidth: root.ringWidth
                capStyle: ShapePath.RoundCap
                fillColor: "transparent"
                PathAngleArc {
                    centerX: root.size / 2; centerY: root.size / 2
                    radiusX: root.size / 2 - root.ringWidth / 2; radiusY: radiusX
                    startAngle: -90; sweepAngle: 70
                }
            }
            RotationAnimation on rotation {
                running: ring.visible && root.animate
                from: 0; to: 360
                duration: 1800  // motion-lint: ignore (scanning spinner = progress indicator)
                loops: Animation.Infinite
            }
        }

        // Glyph (breathes while scanning)
        Item {
            id: glyph
            anchors.centerIn: parent
            width: root.iconSize
            height: root.iconSize
            scale: 1

            SequentialAnimation {
                id: breathe
                running: root.scanning && !root.failing && root.animate && !Appearance.reduceMotion // breathing loop: off under Reduce motion
                loops: Animation.Infinite
                Anim { target: glyph; property: "scale"; to: 1.06; type: Anim.StandardLarge; baseDuration: 1300 }
                Anim { target: glyph; property: "scale"; to: 1.0; type: Anim.StandardLarge; baseDuration: 1300 }
                onRunningChanged: if (!running) settle.restart()
            }
            Anim { id: settle; target: glyph; property: "scale"; to: 1.0; type: Anim.StandardSmall }

            MaterialSymbol {
                anchors.centerIn: parent
                text: root.lockedOut ? "fingerprint_off" : "fingerprint"
                iconSize: root.iconSize
                fill: 1
                opacity: root.success ? 0 : (root.lockedOut ? 0.45 : 1)
                color: root.failing ? root.colError : root.colIcon
                Behavior on opacity { Anim { type: Anim.DefaultEffects } }
                Behavior on color { CAnim { baseDuration: Appearance.animation.motion.defaultEffects } }
            }
            MaterialSymbol {
                anchors.centerIn: parent
                text: "check"
                iconSize: root.iconSize
                fill: 1
                color: root.colOnAccent
                opacity: root.success ? 1 : 0
                scale: root.success ? 1 : 0.7
                Behavior on opacity { Anim { type: Anim.DefaultEffects } }
                Behavior on scale { Anim { type: Anim.Standard } }
            }
        }
    }

    // ~6 px, 3 cycles, 300 ms
    SequentialAnimation {
        id: shake
        Anim { target: shift; property: "x"; to: -6; type: Anim.StandardSmall; baseDuration: 25 }
        Anim { target: shift; property: "x"; to: 6; type: Anim.StandardSmall; baseDuration: 50 }
        Anim { target: shift; property: "x"; to: -6; type: Anim.StandardSmall; baseDuration: 50 }
        Anim { target: shift; property: "x"; to: 5; type: Anim.StandardSmall; baseDuration: 50 }
        Anim { target: shift; property: "x"; to: -4; type: Anim.StandardSmall; baseDuration: 50 }
        Anim { target: shift; property: "x"; to: 2; type: Anim.StandardSmall; baseDuration: 45 }
        Anim { target: shift; property: "x"; to: 0; type: Anim.StandardSmall; baseDuration: 30 }
    }
}
