import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ii.background.widgets.kit

// Vitals in the clock's language: three overlapping sine-cookies (CPU, memory, disk) floating on
// the wallpaper. Each cookie's edge wave follows its load; the CPU cookie warms toward the error
// container with temperature, and a pentagon bubble (the clock's day bubble) carries the °C.
Item {
    id: v
    property string skin: "cookie"
    property real cpu: 0
    property real ram: 0
    property real disk: 0
    property real temp: 0
    property bool cpuKnown: true
    property bool ramKnown: true
    property bool diskKnown: true
    property bool live: true
    // calm until 75 °C, warming to 90 °C, error container above 90 °C
    readonly property real heat: Math.max(0, Math.min(1, (temp - 75) / 15))
    readonly property bool hot: temp > 90
    implicitWidth: 292
    implicitHeight: 262

    function enter() { cpuB.enterAt(0); ramB.enterAt(1); diskB.enterAt(2); tempPop.restart(); }
    function pulse() {}

    Blob {
        id: diskB
        x: 176; y: 146
        size: 108
        sides: 6
        value: v.disk
        numeral: v.diskKnown ? `${Math.round(v.disk * 100)}` : "--"
        unit: v.diskKnown ? "%" : ""
        label: Translation.tr("Disk")
        fill: Kit.c.colTertiaryContainer
        inkColor: Kit.c.colOnTertiaryContainer
        live: v.live
    }
    Blob {
        id: ramB
        x: 160; y: 8
        size: 126
        sides: 8
        value: v.ram
        numeral: v.ramKnown ? `${Math.round(v.ram * 100)}` : "--"
        unit: v.ramKnown ? "%" : ""
        label: Translation.tr("Memory")
        fill: Kit.c.colSecondaryContainer
        inkColor: Kit.c.colOnSecondaryContainer
        live: v.live
    }
    Blob {
        id: cpuB
        x: 4; y: 52
        size: 170
        sides: 10
        value: v.cpu
        numeral: v.cpuKnown ? `${Math.round(v.cpu * 100)}` : "--"
        unit: v.cpuKnown ? "%" : ""
        label: "CPU"
        fill: v.hot ? Kit.c.colErrorContainer : ColorUtils.mix(Kit.c.colErrorContainer, Kit.c.colPrimaryContainer, v.heat * 0.5)
        inkColor: v.hot ? Kit.c.colOnErrorContainer : Kit.c.colOnPrimaryContainer
        live: v.live
    }

    // temperature bubble, hugging the CPU cookie like the clock's day bubble
    Item {
        id: tempBubble
        visible: v.temp > 0
        x: cpuB.x + 2
        y: cpuB.y - 6
        width: 54; height: 54
        SequentialAnimation {
            id: tempPop
            PropertyAction { target: tempBubble; property: "scale"; value: 0 }
            PauseAnimation { duration: Appearance.animation.motion.scaled(200) }
            NumberAnimation { target: tempBubble; property: "scale"; to: 1; duration: Appearance.animation.motion.scaled(320); easing.type: Easing.OutBack; easing.overshoot: 2 }
        }
        MaterialShape {
            id: tempShape
            visible: false
            anchors.fill: parent
            implicitSize: 54
            shape: v.hot ? MaterialShape.Shape.SoftBurst : MaterialShape.Shape.Pentagon
            color: v.hot ? Kit.c.colError : Kit.c.colTertiaryContainer
        }
        StyledDropShadow { target: tempShape }
        MorphText {
            anchors.centerIn: parent
            text: `${Math.round(v.temp)}°`
            font.family: Appearance.font.family.expressive
            font.pixelSize: 17
            font.weight: Font.Black
            color: v.hot ? Kit.c.colOnError : Kit.c.colOnTertiaryContainer
        }
    }
}
