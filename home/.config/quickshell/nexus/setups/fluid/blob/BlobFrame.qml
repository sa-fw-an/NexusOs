// From caelestia-dots/shell, modules/drawers/PanelBlobs.qml and plugin/src/Caelestia/Blobs (GPL-3.0).
import QtQuick
import qs.modules.common
import "."

// The frame around the screen and the shapes that flow out of it, drawn as one surface by blob.frag.
// `shapes`: up to five BlobShape in this item's coordinates.
ShaderEffect {
    id: root
    required property list<BlobShape> shapes
    property real borderLeft: 60
    property real border: 10
    property real frameRadius: 25

    property color color: Appearance.m3colors.m3surface
    property real smoothFactor: 20
    property real invertedRadius: root.frameRadius
    property real shadowSize: 11
    property real shadowStrength: 0.7
    readonly property vector4d screenBox: Qt.vector4d(width, height, 0, 0)
    readonly property vector4d invertedInner: Qt.vector4d((width + root.borderLeft - root.border) / 2, height / 2,
        (width - root.borderLeft - root.border) / 2, height / 2 - root.border)
    readonly property vector4d invertedOuter: Qt.vector4d(width / 2, height / 2, width / 2 + 50, height / 2 + 50) // thicker than what is seen: a closed panel hides in it
    readonly property matrix4x4 none: Qt.matrix4x4(0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    property matrix4x4 r0: root.pack(0)
    property matrix4x4 r1: root.pack(1)
    property matrix4x4 r2: root.pack(2)
    property matrix4x4 r3: root.pack(3)
    property matrix4x4 r4: root.pack(4)
    blending: true
    fragmentShader: Qt.resolvedUrl("blob.frag.qsb")
    Behavior on color { ColorAnimation { duration: Appearance.animation.motion.effect(300) } }

    function step(edge: real, x: real): real {
        const t = Math.max(0, Math.min(1, x / edge));
        return t * t * (3 - 2 * t);
    }
    function boxDistance(px: real, py: real, cx: real, cy: real, hw: real, hh: real): real {
        const dx = Math.abs(px - cx) - hw, dy = Math.abs(py - cy) - hh;
        return Math.hypot(Math.max(dx, 0), Math.max(dy, 0)) + Math.min(Math.max(dx, dy), 0);
    }
    // a corner that lies on the frame or on another shape turns square, so the two join without a notch
    function cornerRadius(s: BlobShape, px: real, py: real): real {
        const i = root.invertedInner, k = root.smoothFactor;
        let f = root.step(k, -root.boxDistance(px, py, i.x, i.y, i.z, i.w));
        for (const o of root.shapes) {
            if (o === s || !o.shown || o.width <= 0 || o.height <= 0) continue;
            const d = root.boxDistance(px, py, o.centreX, o.centreY, o.width / 2, o.height / 2);
            f = Math.min(f, Math.max(root.step(k, d), root.step(k, -d)));
        }
        return Math.max(2, Math.min(s.radius, s.width / 2, s.height / 2) * f);
    }
    function pack(index: int): matrix4x4 {
        const s = root.shapes[index] ?? null;
        if (!s || !s.shown || s.width <= 0 || s.height <= 0) return root.none;
        const hw = s.width / 2, hh = s.height / 2, cx = s.centreX, cy = s.centreY;
        const a = s.m00, b = s.m01, d = s.m11, det = a * d - b * b || 1;
        const eig = (a + d) / 2 - Math.sqrt((a - d) * (a - d) / 4 + b * b);
        const shx = Math.abs(a) * hw + Math.abs(b) * hh, shy = Math.abs(b) * hw + Math.abs(d) * hh;
        return Qt.matrix4x4(
            cx, d / det, eig, root.cornerRadius(s, cx + hw, cy - hh),
            cy, -b / det, shx, root.cornerRadius(s, cx + hw, cy + hh),
            hw, -b / det, shy, root.cornerRadius(s, cx - hw, cy + hh),
            hh, a / det, 0, root.cornerRadius(s, cx - hw, cy - hh));
    }
}
