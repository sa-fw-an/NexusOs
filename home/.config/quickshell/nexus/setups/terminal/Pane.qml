// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/ansi/style/TFrame.qml): a pane with its title and its state written into the line around it.
import QtQuick
import QtQuick.Shapes

Item {
    id: root
    property string title: ""
    property string status: ""
    property string empty: ""
    property bool lit: false
    property color tone: Tui.accent // of the line and the title while it is lit
    property string size: "m"
    property bool live: true
    property bool preview: false
    function enter() { come.restart(); }
    readonly property int cols: Tui.cols(width + 2 * out - 2 * padX)
    readonly property int rows: Tui.rows(height + 2 * out - padT - 8)
    readonly property int padX: Tui.cw + 5
    readonly property int padT: Tui.ch
    // Widgets keep 16 px between them. A pane paints its half of that, so neighbours make one board.
    readonly property int out: preview ? 0 : 8
    default property alias inside: body.data
    Rectangle { anchors { fill: parent; margins: -root.out } color: Tui.ground }
    Shape {
        id: box
        anchors { fill: parent; margins: -root.out }
        preferredRendererType: Shape.CurveRenderer
        readonly property real e: 4.5
        readonly property real t: Math.round(Tui.ch / 2) + 0.5
        readonly property real r: 7
        readonly property real x1: head.x + root.out + head.width + 4            // the line starts after the title
        readonly property real x2: root.status !== "" ? foot.x + root.out - 4 : width - e - r
        ShapePath {
            strokeColor: root.lit ? root.tone : Tui.line
            strokeWidth: 1
            fillColor: "transparent"
            startX: box.x1; startY: box.t
            PathLine { x: Math.max(box.x1, box.x2); y: box.t }
            PathMove { x: box.width - box.e - box.r; y: box.t }
            PathArc { x: box.width - box.e; y: box.t + box.r; radiusX: box.r; radiusY: box.r }
            PathLine { x: box.width - box.e; y: box.height - box.e - box.r }
            PathArc { x: box.width - box.e - box.r; y: box.height - box.e; radiusX: box.r; radiusY: box.r }
            PathLine { x: box.e + box.r; y: box.height - box.e }
            PathArc { x: box.e; y: box.height - box.e - box.r; radiusX: box.r; radiusY: box.r }
            PathLine { x: box.e; y: box.t + box.r }
            PathArc { x: box.e + box.r; y: box.t; radiusX: box.r; radiusY: box.r }
        }
    }
    T { id: head; x: root.padX + 2 - root.out; y: -root.out; text: root.title; font.bold: true; color: root.lit ? root.tone : Tui.soft; width: Math.min(implicitWidth, root.width - 2 * root.padX) }
    T { id: foot; y: -root.out; anchors { right: parent.right; rightMargin: root.padX + 2 - root.out } text: root.status; color: Tui.dim; visible: text !== ""; width: Math.min(implicitWidth, Math.max(0, root.width - head.width - 2 * root.padX - 30)) }
    Item { id: body; x: root.padX - root.out; y: root.padT - root.out; width: root.cols * Tui.cw; height: root.rows * Tui.ch; visible: root.empty === ""; clip: true }
    T { visible: root.empty !== ""; anchors.centerIn: parent; width: Math.min(implicitWidth, root.width - 4 * Tui.cw); text: root.empty; color: Tui.dim }
    Item { // it is written in, row by row
        id: veil
        property real shown: 1
        NumberAnimation { id: come; target: veil; property: "shown"; from: 0; to: 1; duration: 260; easing.type: Easing.OutCubic }
    }
    opacity: veil.shown
}
