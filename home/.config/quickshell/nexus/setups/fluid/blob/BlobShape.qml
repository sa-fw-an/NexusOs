// From caelestia-dots/shell, plugin/src/Caelestia/Blobs/blobrect.cpp (GPL-3.0), rewritten in QML.
import QtQuick
import qs.modules.common

// One shape that flows out of the frame. It stretches along its movement and springs back; `matrix` is that
// deformation around its centre, for the content on top.
Item {
    id: root
    property bool shown: true
    property real radius: 25
    property real deformScale: 0.15 // share of the speed that goes into the stretch
    property real stiffness: 200
    property real damping: 16

    property real m00: 1
    property real m01: 0
    property real m11: 1
    readonly property matrix4x4 matrix: {
        const cx = width / 2, cy = height / 2;
        return Qt.matrix4x4(m00, m01, 0, cx - m00 * cx - m01 * cy, m01, m11, 0, cy - m01 * cx - m11 * cy, 0, 0, 1, 0, 0, 0, 0, 1);
    }

    readonly property real centreX: x + width / 2
    readonly property real centreY: y + height / 2
    onCentreXChanged: root.wake()
    onCentreYChanged: root.wake()
    onShownChanged: if (!root.shown) root.rest()

    property real lastX: 0
    property real lastY: 0
    property real v00: 0
    property real v01: 0
    property real v11: 0
    function wake(): void {
        if (physics.running || !root.shown || Appearance.reduceMotion) return;
        root.lastX = root.centreX;
        root.lastY = root.centreY;
        physics.running = true;
    }
    function rest(): void {
        physics.running = false;
        root.m00 = root.m11 = 1;
        root.m01 = root.v00 = root.v01 = root.v11 = 0;
    }
    FrameAnimation {
        id: physics
        running: false
        onTriggered: {
            const dt = frameTime;
            if (dt < 0.001) return;
            const vx = (root.centreX - root.lastX) / dt, vy = (root.centreY - root.lastY) / dt;
            root.lastX = root.centreX;
            root.lastY = root.centreY;
            if (dt > 0.1) return; // a held-up frame says nothing about the speed
            const speed = Math.sqrt(vx * vx + vy * vy);
            let t00 = 1, t01 = 0, t11 = 1;
            if (speed > 5) {
                const stretch = 1 + Math.min(speed * root.deformScale / 10000, 0.35), squeeze = 1 / stretch;
                const c = vx / speed, s = vy / speed;
                t00 = stretch * c * c + squeeze * s * s;
                t01 = (stretch - squeeze) * c * s;
                t11 = stretch * s * s + squeeze * c * c;
            }
            // friction from the new speed: the spring stays calm on slow frames
            const k = root.stiffness * dt, damp = 1 / (1 + root.damping * dt);
            root.v00 = (root.v00 - k * (root.m00 - t00)) * damp;
            root.v01 = (root.v01 - k * (root.m01 - t01)) * damp;
            root.v11 = (root.v11 - k * (root.m11 - t11)) * damp;
            root.m00 += root.v00 * dt;
            root.m01 += root.v01 * dt;
            root.m11 += root.v11 * dt;
            const off = Math.abs(root.m00 - 1) + Math.abs(root.m01) + Math.abs(root.m11 - 1);
            if (speed < 5 && off < 0.004 && Math.abs(root.v00) + Math.abs(root.v01) + Math.abs(root.v11) < 0.05) root.rest();
        }
    }
}
