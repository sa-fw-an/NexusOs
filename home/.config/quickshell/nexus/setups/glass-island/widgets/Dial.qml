// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/iris/widgets/FaceDial.qml).
import QtQuick
import QtQuick.Shapes
import ".."

Item {
    id: root
    required property Look look
    property date time
    property bool seconds: true
    property string caption: ""
    readonly property real r: Math.min(width, height) / 2
    readonly property real cx: width / 2
    readonly property real cy: height / 2
    function spot(angle: real, radius: real): point { const a = angle * Math.PI / 180; return Qt.point(cx + Math.sin(a) * radius, cy - Math.cos(a) * radius); }
    function ticks(major: bool): var {
        const l = [];
        for (let i = 0; i < 60; i++) if ((i % 5 === 0) === major) l.push([spot(i * 6, r * (major ? 0.86 : 0.9)), spot(i * 6, r * 0.96)]);
        return l;
    }
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath { strokeColor: root.look.third; strokeWidth: Math.max(1, root.r * 0.014); capStyle: ShapePath.RoundCap; fillColor: "transparent"; PathMultiline { paths: root.ticks(false) } }
        ShapePath { strokeColor: root.look.second; strokeWidth: Math.max(1.2, root.r * 0.026); capStyle: ShapePath.RoundCap; fillColor: "transparent"; PathMultiline { paths: root.ticks(true) } }
    }
    Repeater {
        model: 12
        Label {
            required property int index
            readonly property point at: root.spot(index * 30, root.r * 0.68)
            look: root.look
            x: Math.round(at.x - width / 2)
            y: Math.round(at.y - height / 2)
            text: index === 0 ? 12 : index
            color: index % 3 === 0 ? root.look.ink : root.look.second
            font.pixelSize: Math.max(9, Math.round(root.r * 0.2))
            font.weight: Font.DemiBold
        }
    }
    readonly property real hours: time.getHours() % 12 + time.getMinutes() / 60
    Label { // on the side where the hour hand is not
        look: root.look
        visible: text !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.round(root.cy + (root.hours >= 9.5 || root.hours < 2.5 ? 0.38 : -0.38) * root.r - height / 2)
        text: root.caption
        color: root.look.second
        font.pixelSize: Math.max(9, Math.round(root.r * 0.15))
        font.weight: Font.DemiBold
    }
    // bars turned about the centre: a tick only rotates them, a Shape would build its geometry again
    component Hand: Item {
        id: hand
        property real from: 0
        property real to
        property real thick
        property color tone: root.look.ink
        x: root.cx
        y: root.cy
        Rectangle { x: -hand.thick / 2; y: -hand.to - hand.thick / 2; width: hand.thick; height: hand.to - hand.from + hand.thick; radius: width / 2; color: hand.tone; antialiasing: true }
    }
    readonly property real minuteTurn: time.getMinutes() * 6 + (seconds ? time.getSeconds() / 10 : 0)
    Hand { rotation: root.hours * 30; to: root.r * 0.16; thick: Math.max(1, root.r * 0.03) }
    Hand { rotation: root.minuteTurn; to: root.r * 0.16; thick: Math.max(1, root.r * 0.03) }
    Hand { rotation: root.hours * 30; from: root.r * 0.16; to: root.r * 0.52; thick: Math.max(2.4, root.r * 0.085) }
    Hand { rotation: root.minuteTurn; from: root.r * 0.16; to: root.r * 0.8; thick: Math.max(2, root.r * 0.065) }
    Hand { visible: root.seconds; rotation: root.time.getSeconds() * 6; from: -root.r * 0.16; to: root.r * 0.86; thick: Math.max(1, root.r * 0.022); tone: root.look.accent }
    Rectangle {
        anchors.centerIn: parent
        width: Math.max(4, root.r * 0.1); height: width; radius: width / 2
        color: root.look.accent
        Rectangle { anchors.centerIn: parent; width: Math.max(1.5, parent.width * 0.4); height: width; radius: width / 2; color: root.look.surface }
    }
}
