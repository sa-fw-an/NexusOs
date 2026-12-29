import QtQuick
import qs.modules.ii.background.widgets.kit

// label left, value right, optional icon and state dot. 26 px, like a compact Settings row.
Item {
    id: row
    required property Look look
    property string icon: ""
    property string label: ""
    property string value: ""
    property string level: ""
    property bool dots: false            // keep room for a dot so values line up
    width: parent?.width ?? 0
    implicitHeight: 26
    KitIcon {
        id: glyph
        visible: row.icon.length > 0
        anchors.verticalCenter: parent.verticalCenter
        text: row.icon
        iconSize: 16
        color: row.look.sub
    }
    KitText {
        id: lab
        anchors.verticalCenter: parent.verticalCenter
        x: row.icon.length > 0 ? 24 : 0 // not glyph.visible: that also changes while the widget is taken down
        width: Math.min(implicitWidth, row.width - x)
        text: row.label
        elide: Text.ElideRight
        font.family: row.look.font
        font.pixelSize: row.look.body
        color: row.value.length > 0 ? row.look.sub : row.look.fg
    }
    MorphText {
        anchors.verticalCenter: parent.verticalCenter
        anchors.right: parent.right
        anchors.rightMargin: row.dots || row.level.length > 0 ? 16 : 0
        width: Math.max(0, row.width - lab.x - lab.width - 12 - anchors.rightMargin)
        horizontalAlignment: Text.AlignRight
        text: row.value
        elide: Text.ElideMiddle
        font.family: row.look.font
        font.pixelSize: row.look.body
        font.features: ({ "tnum": 1 })
        color: row.look.fg
    }
    StateDot {
        visible: row.level.length > 0
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        level: row.level || "off"
        skin: row.look.ink ? "ink" : "cookie"
    }
}
