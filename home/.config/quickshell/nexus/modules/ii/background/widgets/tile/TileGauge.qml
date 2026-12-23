import QtQuick
import qs.modules.common.widgets
import qs.modules.ii.background.widgets.kit

// Ring with its number inside, label and detail under it.
Column {
    id: g
    required property Look look
    property string label: ""
    property string detail: ""
    property real value: 0
    property bool ready: true
    property color tint: look.accent
    property int size: 60
    property real shown: 0
    function follow() { if (!ready) shown = 0; else if (Math.abs(value - shown) >= 0.03) shown = value; }
    onValueChanged: follow()
    onReadyChanged: follow()
    Component.onCompleted: follow()
    spacing: 0
    Item {
        anchors.horizontalCenter: parent.horizontalCenter
        width: g.size; height: g.size
        CircularProgress {
            anchors.fill: parent
            implicitSize: g.size
            lineWidth: 5
            gapAngle: 14
            value: g.shown
            colPrimary: g.tint
            colSecondary: g.look.track
            animationDuration: Kit.slow
        }
        TileValue {
            anchors.centerIn: parent
            look: g.look
            size: 18
            spacing: 1
            value: g.ready ? `${Math.round(g.value * 100)}` : "--"
            unit: g.ready ? "%" : ""
        }
    }
    KitText {
        anchors.horizontalCenter: parent.horizontalCenter
        topPadding: 5
        text: g.label
        font.family: g.look.font
        font.pixelSize: g.look.body
        font.weight: Font.Medium
        color: g.look.fg
    }
    KitText {
        anchors.horizontalCenter: parent.horizontalCenter
        text: g.detail
        font.family: g.look.font
        font.pixelSize: g.look.caption
        font.features: ({ "tnum": 1 })
        color: g.look.sub
    }
}
