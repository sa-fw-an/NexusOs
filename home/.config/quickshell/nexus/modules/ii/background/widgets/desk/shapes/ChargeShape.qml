import QtQuick
import QtQuick.Shapes
import qs.modules.common.effects
import Quickshell.Services.UPower
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.desk.cookie

// Charge in the clock's language: a 9-sided cookie that fills with liquid; while charging, one
// wave passes when power arrives, when the desktop shows again and at each new percent. Percentage as the numeral, state in a pill below.
Item {
    id: c
    property string skin: "cookie"
    property bool live: true
    readonly property real pct: Battery.percentage
    readonly property bool onAc: !UPower.onBattery
    readonly property bool charging: Battery.isCharging
    readonly property bool low: Battery.isLowAndNotCharging
    readonly property color liquidColor: low ? Kit.c.colError : charging ? Kit.c.colPrimary : Kit.c.colSecondaryContainer
    function hm(sec) {
        if (!(sec > 0)) return "";
        const tm = Math.max(1, Math.round(sec / 60)), h = Math.floor(tm / 60), m = tm % 60; // 59.5 min read "1 h 60 min"
        return h > 0 ? (m > 0 ? `${h} h ${m} min` : `${h} h`) : `${m} min`;
    }
    readonly property string status: !Battery.available ? Translation.tr("No battery")
        : charging ? (hm(Battery.timeToFull) ? Translation.tr("Charging · %1 to full").arg(hm(Battery.timeToFull)) : Translation.tr("Charging"))
        : onAc ? (UPower.displayDevice.state === UPowerDeviceState.FullyCharged ? Translation.tr("Fully charged") : Translation.tr("Plugged in, not charging")) : (hm(Battery.timeToEmpty) ? Translation.tr("%1 left").arg(hm(Battery.timeToEmpty)) : Translation.tr("On battery"))
    implicitWidth: 220
    implicitHeight: 236

    readonly property int shownPct: Math.round(pct * 100)
    // The path repeats every 180 px, so a full pass ends where it began and the surface can rest there.
    function ripple() { if (charging && live && !Appearance.reduceMotion && !wave.running) wave.start(); }
    onChargingChanged: ripple()
    onLiveChanged: ripple()
    onShownPctChanged: ripple()
    Component.onCompleted: ripple()
    NumberAnimation { id: wave; target: surface; property: "x"; from: 0; to: -180; duration: 2600; easing.type: Easing.InOutSine }

    function enter() { rise.restart(); }
    function pulse() {}
    NumberAnimation { id: rise; target: liquid; property: "intro"; from: 0; to: 1; duration: Appearance.animation.motion.scaled(700); easing.type: Easing.OutCubic }

    Item {
        id: vessel
        width: 180; height: 180
        anchors.horizontalCenter: parent.horizontalCenter
        y: 6
        MaterialShape { id: maskShape; anchors.fill: parent; implicitSize: 180; shape: MaterialShape.Shape.Cookie9Sided; color: c.charging || c.low ? Kit.c.colPrimaryContainer : Kit.m.m3surfaceContainerHigh; visible: false }
        StyledDropShadow { target: maskShape }
        Item {
            id: liquid
            anchors.fill: parent
            property real level: c.pct
            property real intro: 1
            Behavior on level { NumberAnimation { duration: Appearance.animation.motion.scaled(400); easing.type: Easing.OutCubic } }
            layer.enabled: true
            layer.effect: OpacityMask { maskSource: maskShape }
            Item {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                height: parent.height * liquid.level * liquid.intro
                Rectangle { anchors.fill: parent; anchors.topMargin: 5; color: c.liquidColor }
                Shape {
                    id: surface
                    y: -5
                    width: 360; height: 12
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        fillColor: c.liquidColor
                        strokeWidth: 0
                        startX: 0; startY: 10
                        PathCubic { x: 90; y: 10; control1X: 22; control1Y: 0; control2X: 68; control2Y: 0 }
                        PathCubic { x: 180; y: 10; control1X: 112; control1Y: 20; control2X: 158; control2Y: 20 }
                        PathCubic { x: 270; y: 10; control1X: 202; control1Y: 0; control2X: 248; control2Y: 0 }
                        PathCubic { x: 360; y: 10; control1X: 292; control1Y: 20; control2X: 338; control2Y: 20 }
                        PathLine { x: 360; y: 16 }
                        PathLine { x: 0; y: 16 }
                    }
                }
            }
        }
        Row {
            anchors.centerIn: parent
            MorphText {
                id: pctText
                text: Battery.available ? `${Math.round(c.pct * 100)}` : "—"
                font.family: Appearance.font.family.expressive
                font.pixelSize: 54
                font.letterSpacing: Appearance.font.digitSpacing(54)
                font.weight: Font.Black
                color: liquid.level > 0.55 ? (c.low ? Kit.c.colOnError : c.charging ? Kit.c.colOnPrimary : Kit.c.colOnSecondaryContainer) : Kit.c.colOnPrimaryContainer
            }
            KitText {
                anchors.baseline: pctText.baseline
                text: "%"
                font.family: Appearance.font.family.expressive
                font.pixelSize: 20
                font.weight: Font.Bold
                color: pctText.color
            }
        }
        OrbitPlace { cx: 90; cy: 90; radius: 92; angle: 225
            visible: c.charging || c.onAc
            RimBubble { clickable: false; size: 46; shape: MaterialShape.Shape.Pentagon
                glyph: c.charging ? "bolt" : "power"
                fill: Kit.c.colTertiaryContainer; inkColor: Kit.c.colOnTertiaryContainer
                tip: Battery.health > 0 ? `${Translation.tr("Health")} ${Math.round(Battery.health)}%` : "" } }
    }
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: st.implicitWidth + 28
        height: 30
        radius: Appearance.style.radius(15)
        color: Kit.c.colSecondaryContainer
        layer.enabled: true
        layer.effect: DropShadow { radius: 8; samples: 17; color: Kit.c.colShadow; transparentBorder: true }
        MorphText {
            id: st
            anchors.centerIn: parent
            text: c.status
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.weight: Font.Medium
            color: Kit.c.colOnSecondaryContainer
        }
    }
}
