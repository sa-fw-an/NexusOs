pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Shapes

// NexusOS cookie: a circle with soft scallops (same shape family as the desktop clock)
Shape {
    id: ck
    property real lobes: 9
    property real depth: 0.08
    required property color fill
    preferredRendererType: Shape.CurveRenderer
    readonly property var pts: {
        const n = 90, r = Math.min(width, height) / 2, out = [];
        for (let i = 0; i <= n; i++) {
            const t = i / n * 2 * Math.PI;
            const rr = r * (1 - ck.depth) + r * ck.depth * Math.cos(ck.lobes * t);
            out.push(Qt.point(width / 2 + rr * Math.cos(t), height / 2 + rr * Math.sin(t)));
        }
        return out;
    }
    ShapePath {
        fillColor: ck.fill
        strokeWidth: -1
        PathPolyline { path: ck.pts }
    }
}
