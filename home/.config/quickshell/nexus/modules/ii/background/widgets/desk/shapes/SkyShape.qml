import QtQuick
import QtQuick.Shapes
import Qt5Compat.GraphicalEffects
import Quickshell.Services.UPower
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.desk.cookie

// Sky in the clock's language: one big Material shape that morphs (morph.js, via MaterialShape)
// between sun, cloud, rain, snow and storm forms, the temperature in a rim bubble, the place in a pill.
Item {
    id: k
    property string skin: "cookie"
    property bool live: true
    readonly property var w: Weather.data
    // Weather.condition / Weather.hasData, shared with the Dashboard and the lock glance
    readonly property bool hasData: Weather.hasData
    readonly property string kind: Weather.condition.kind
    readonly property string icon: hasData ? Weather.condition.icon : "location_searching"
    readonly property var form: {
        if (!hasData) return MaterialShape.Shape.Cookie4Sided;
        switch (k.kind) {
        case "thunder": return MaterialShape.Shape.SoftBoom;
        case "snow": return MaterialShape.Shape.Flower;
        case "rain": return MaterialShape.Shape.Bun;
        case "fog": return MaterialShape.Shape.Oval;
        case "partly": return MaterialShape.Shape.Sunny;
        case "cloud": return MaterialShape.Shape.Puffy;
        default: return MaterialShape.Shape.VerySunny;
        }
    }
    readonly property color fill: kind === "thunder" ? Kit.c.colErrorContainer
        : (kind === "rain" || kind === "snow") ? Kit.c.colSecondaryContainer
        : Kit.c.colPrimaryContainer
    readonly property color fore: kind === "thunder" ? Kit.c.colOnErrorContainer
        : (kind === "rain" || kind === "snow") ? Kit.c.colOnSecondaryContainer
        : Kit.c.colOnPrimaryContainer
    readonly property string condition: hasData ? Weather.condition.text : ""
    implicitWidth: 248
    implicitHeight: 270

    function enter() { pop.restart(); tempB.enterAt(1); }
    function pulse() {}
    SequentialAnimation {
        id: pop
        PropertyAction { target: shapeShadow; property: "scale"; value: 0.7 }
        PropertyAction { target: shapeShadow; property: "opacity"; value: 0 }
        ParallelAnimation {
            NumberAnimation { target: shapeShadow; property: "opacity"; to: 1; duration: Appearance.animation.motion.effect(260); easing.type: Easing.OutCubic }
            NumberAnimation { target: shapeShadow; property: "scale"; to: 1; duration: Appearance.animation.motion.scaled(320); easing.type: Easing.OutBack; easing.overshoot: 1.5 }
        }
    }

    Item {
        id: core
        width: 200; height: 200
        anchors.horizontalCenter: parent.horizontalCenter
        y: 10
        MaterialShape {
            id: skyShape
            visible: false
            anchors.fill: parent
            implicitSize: 200
            shape: k.form
            color: k.fill
            Behavior on color { ColorAnimation { duration: Appearance.animation.motion.effect(320) } }
        }
        StyledDropShadow { id: shapeShadow; target: skyShape }
        Column {
            anchors.centerIn: parent
            spacing: 0
            KitIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                text: k.icon
                iconSize: 64
                color: k.fore
            }
            KitText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: k.hasData ? k.condition : Weather.stateText
                font.pixelSize: Appearance.font.pixelSize.smallie
                font.weight: Font.DemiBold
                color: k.fore
            }
        }
        OrbitPlace { cx: 100; cy: 100; radius: 100; angle: 320
            visible: k.hasData
            RimBubble { id: tempB; clickable: false; size: 62; shape: MaterialShape.Shape.Pentagon
                label: `${k.w?.temp || ""}`.replace("°C", "°").replace("°F", "°")
                fill: Kit.c.colTertiaryContainer; inkColor: Kit.c.colOnTertiaryContainer
                tip: k.hasData ? `feels ${k.w.tempFeelsLike} · humidity ${k.w.humidity} · wind ${k.w.wind}` : "" } }
    }
    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: place.implicitWidth + 28
        height: 30
        radius: Appearance.style.radius(15)
        color: Kit.c.colSecondaryContainer
        layer.enabled: true
        layer.effect: DropShadow { radius: 8; samples: 17; color: Kit.c.colShadow; transparentBorder: true }
        KitText {
            id: place
            anchors.centerIn: parent
            text: k.hasData ? `${k.w.city}` : "Set a city in Settings › Desktop to pin it"
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.weight: Font.Medium
            color: Kit.c.colOnSecondaryContainer
        }
    }
}
