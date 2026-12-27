// From impasto (github.com/andreumassanet/impasto), desktop/faces/sticker/Cut.qml. GPL-3.0.
import QtQuick
import QtQuick.Effects
import QtQuick.Shapes

import "../theme"
import "../services"

Item {
    id: root

    property string shape: "circle"
    property int lobes: 12
    property real depth: 0.07
    property real turn: 0
    property color fill: Theme.stickerPaper
    property color paper: Theme.stickerPaper
    property string seed: ""

    property real lean: Theme.stickerLean

    readonly property real side: Math.min(root.width, root.height)
    property real edge: Math.max(2.5, root.side * Theme.stickerEdge)

    default property alias content: inside.data

    rotation: {
        let hash = 0
        for (let index = 0; index < root.seed.length; index++)
            hash = (hash * 31 + root.seed.charCodeAt(index)) % 1009
        return root.seed === "" ? 0 : (hash % 2 === 0 ? 1 : -1) * root.lean * (0.25 + (hash % 97) / 97 * 0.75)
    }
    antialiasing: true

    property bool shadow: true

    RectangularShadow {
        anchors.fill: parent
        anchors.margins: root.shape === "cookie" ? root.side * root.depth : 0
        visible: root.shadow
        radius: root.shape === "soft" ? root.side * 0.24 : root.side / 2
        blur: Math.max(6, root.side * 0.09)
        offset.y: Math.max(2, root.side * 0.025)
        color: "#4d000000"
    }

    Rectangle {
        anchors.fill: parent
        visible: root.shape !== "cookie"
        antialiasing: true
        radius: root.shape === "soft" ? root.side * 0.24 : root.side / 2
        color: root.fill
        border.width: root.edge
        border.color: root.paper
    }

    Shape {
        anchors.fill: parent
        visible: root.shape === "cookie"
        preferredRendererType: Shape.CurveRenderer

        ShapePath {
            fillColor: root.fill
            strokeColor: root.paper
            strokeWidth: 2 * root.edge
            joinStyle: ShapePath.RoundJoin

            PathPolyline {
                path: {
                    const points = []
                    const middleX = root.width / 2
                    const middleY = root.height / 2
                    const reach = root.side / 2 - root.edge
                    const steps = Math.max(96, root.lobes * 16)
                    for (let step = 0; step <= steps; step++) {
                        const angle = step / steps * 2 * Math.PI
                        const radius = reach * (1 - root.depth
                            + root.depth * Math.cos(root.lobes * (angle + root.turn)))
                        points.push(Qt.point(middleX + radius * Math.cos(angle),
                                             middleY + radius * Math.sin(angle)))
                    }
                    return points
                }
            }
        }
    }

    Item {
        id: inside

        anchors.fill: parent
    }
}
