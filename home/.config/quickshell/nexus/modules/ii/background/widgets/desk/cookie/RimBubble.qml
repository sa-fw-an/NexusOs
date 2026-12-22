import QtQuick
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.background.widgets.kit

// A clock-style bubble (shape + glyph) sitting on a cookie's rim; it is a button.
Item {
    id: rb
    property real size: 52
    property var shape: MaterialShape.Shape.Pentagon
    property string glyph: ""
    property string label: ""        // text instead of a glyph (e.g. "1.8", "77°")
    property string caption: ""      // tiny unit under the label ("SSH", "load", "KB/s")
    property real outline: 0          // hairline outline width (keeps pale bubbles visible in light mode)
    property string tip: ""          // hover bubble
    property bool clickable: true
    property color fill: Kit.c.colSecondaryContainer
    property color inkColor: Kit.c.colOnSecondaryContainer
    signal activated()
    width: size; height: size

    function enterAt(i) { popIn.delay = 120 + i * 60; popIn.restart(); }
    SequentialAnimation {
        id: popIn
        property int delay: 0
        PropertyAction { target: rb; property: "scale"; value: 0 }
        PauseAnimation { duration: popIn.delay }
        NumberAnimation { target: rb; property: "scale"; to: 1; duration: Appearance.animation.motion.scaled(320); easing.type: Easing.OutBack; easing.overshoot: 2 }
    }

    // hairline outline: the same shape 1 px larger, behind the bubble (ShapeCanvas borders draw a box)
    MaterialShape {
        visible: rb.outline > 0
        anchors.centerIn: parent
        implicitSize: rb.size + 2 * rb.outline
        shape: rb.shape
        color: Qt.alpha(Kit.m.m3onSurface, 0.22)
        rotation: s.rotation
    }
    MaterialShape {
        id: s
        visible: false
        anchors.fill: parent
        implicitSize: rb.size
        shape: rb.shape
        color: rb.fill
        rotation: m.pressed ? 18 : 0
        Behavior on rotation { NumberAnimation { duration: Appearance.animation.motion.scaled(220); easing.type: Easing.OutBack } }
    }
    StyledDropShadow { target: s; scale: m.containsMouse ? 1.08 : 1; Behavior on scale { NumberAnimation { duration: Appearance.animation.motion.scaled(180); easing.type: Easing.OutCubic } } }
    Column {
        anchors.centerIn: parent
        anchors.verticalCenterOffset: rb.caption.length > 0 ? 1 : 0
        visible: rb.label.length > 0
        spacing: -3
        MorphText {
            anchors.horizontalCenter: parent.horizontalCenter
            text: rb.label
            font.family: Appearance.font.family.expressive
            font.pixelSize: Math.round(rb.size * (rb.caption.length > 0 ? (rb.label.length > 3 ? 0.22 : 0.27) : (rb.label.length > 3 ? 0.26 : 0.32)))
            font.weight: Font.Black
            color: rb.inkColor
        }
        KitText {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: rb.caption.length > 0
            text: rb.caption
            font.pixelSize: 11
            font.weight: Font.Bold
            color: rb.inkColor
            opacity: 0.8
        }
    }
    KitIcon {
        anchors.centerIn: parent
        visible: rb.label.length === 0
        text: rb.glyph
        iconSize: Math.round(rb.size * 0.46)
        color: rb.inkColor
        scale: m.containsMouse ? 1.08 : 1
        Behavior on scale { NumberAnimation { duration: Appearance.animation.motion.scaled(180); easing.type: Easing.OutCubic } }
    }
    MouseArea {
        id: m
        anchors.fill: parent
        hoverEnabled: true
        enabled: rb.clickable || rb.tip.length > 0
        acceptedButtons: rb.clickable ? Qt.LeftButton : Qt.NoButton
        cursorShape: rb.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: rb.activated()
    }
    Rectangle { // tooltip
        visible: opacity > 0
        opacity: m.containsMouse && rb.tip.length > 0 ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Appearance.animation.motion.effect(140) } }
        z: 20
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.top
        anchors.bottomMargin: 4
        width: tipT.implicitWidth + 16
        height: 24
        radius: Appearance.style.radius(12)
        color: Kit.c.colTooltip
        KitText { id: tipT; anchors.centerIn: parent; text: rb.tip; font.pixelSize: Appearance.font.pixelSize.smaller; color: Kit.c.colOnTooltip }
    }
}
