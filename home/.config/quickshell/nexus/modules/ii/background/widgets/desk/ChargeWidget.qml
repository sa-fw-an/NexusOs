import QtQuick
import QtQuick.Layouts
import QtQuick.Shapes
import Qt5Compat.GraphicalEffects
import Quickshell.Services.UPower
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.desk.shapes

// Charge: battery as a cookie filled with liquid. The surface waves only while charging
// (and visible); otherwise it is still. Data: Battery service (UPower).
DeskWidget {
    id: root

    readonly property real pct: Battery.percentage
    readonly property bool onAc: !UPower.onBattery
    readonly property bool charging: Battery.isCharging
    readonly property string role: (!onAc && pct <= 0.15) ? "error" : (!onAc && pct <= 0.3) ? "tertiary" : "primary"
    function hm(sec) {
        if (!(sec > 0)) return "";
        const tm = Math.max(1, Math.round(sec / 60)), h = Math.floor(tm / 60), m = tm % 60; // 59.5 min read "1 h 60 min"
        return h > 0 ? (m > 0 ? `${h} h ${m} min` : `${h} h`) : `${m} min`;
    }
    readonly property string status: !Battery.available ? "No battery"
        : charging ? (hm(Battery.timeToFull) ? `Charging · full in ${hm(Battery.timeToFull)}` : "Charging")
        : onAc ? "Plugged in"
        : (hm(Battery.timeToEmpty) ? `${hm(Battery.timeToEmpty)} left` : "On battery")

    // Cookie skin: shapes floating on the wallpaper like the clock. Ink skin: the retro card.
    readonly property bool useCookie: root.skin !== "ink"
    Loader {
        id: layoutLoader
        sourceComponent: root.useCookie ? cookieLayout : cardLayout
        onLoaded: { root.card = item; item.skin = root.skin; if (root.live) item.enter(); }
    }
    Component {
        id: cardLayout
        HomeCard {
            id: card
            title: Translation.tr("Charge")
            showHeader: false
            contentWidth: 276

            RowLayout {
                Layout.fillWidth: true
                spacing: 14
                function enterAt(i) { rise.restart(); }
                NumberAnimation { id: rise; target: liquid; property: "intro"; from: 0; to: 1; duration: Appearance.animation.motion.scaled(600); easing.type: Easing.OutCubic }

                Item {
                    id: vessel
                    implicitWidth: 96
                    implicitHeight: 96
                    visible: !card.ink
                    // mask shape
                    MaterialShape {
                        id: maskShape
                        anchors.fill: parent
                        implicitSize: 96
                        shape: MaterialShape.Shape.Cookie9Sided
                        color: "white"
                        visible: false
                    }
                    Item {
                        id: liquid
                        anchors.fill: parent
                        property real level: root.pct
                        property real intro: 1
                        Behavior on level { NumberAnimation { duration: Kit.slow; easing.type: Easing.OutCubic } }
                        layer.enabled: true
                        layer.effect: OpacityMask { maskSource: maskShape }
                        Rectangle { anchors.fill: parent; color: Kit.container(root.role) }
                        // liquid body + wave crest (the crest slides sideways only while charging)
                        Item {
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            height: parent.height * liquid.level * liquid.intro
                            Rectangle { anchors.fill: parent; anchors.topMargin: 4; color: Kit.accent(root.role) }
                            Shape {
                                id: wave
                                y: -4
                                width: 192
                                height: 10
                                preferredRendererType: Shape.CurveRenderer
                                ShapePath {
                                    fillColor: Kit.accent(root.role)
                                    strokeWidth: 0
                                    startX: 0; startY: 8
                                    PathCubic { x: 48; y: 8; control1X: 12; control1Y: 0; control2X: 36; control2Y: 0 }
                                    PathCubic { x: 96; y: 8; control1X: 60; control1Y: 16; control2X: 84; control2Y: 16 }
                                    PathCubic { x: 144; y: 8; control1X: 108; control1Y: 0; control2X: 132; control2Y: 0 }
                                    PathCubic { x: 192; y: 8; control1X: 156; control1Y: 16; control2X: 180; control2Y: 16 }
                                    PathLine { x: 192; y: 14 }
                                    PathLine { x: 0; y: 14 }
                                }
                                NumberAnimation on x {
                                    running: root.charging && root.live && !Appearance.reduceMotion // (static wave)
                                    from: 0; to: -96; duration: 1800; loops: Animation.Infinite
                                }
                            }
                        }
                    }
                    KitIcon {
                        anchors.centerIn: parent
                        visible: root.charging || root.onAc
                        text: root.charging ? "bolt" : "power"
                        iconSize: 30
                        // sits on the liquid once it is above the middle, otherwise on the empty cookie
                        color: liquid.level > 0.5 ? (root.role === "error" ? Kit.c.colOnError : Kit.c.colOnPrimary) : Kit.onContainer(root.role)
                    }
                }
                // ink: a hard battery outline with a stepped fill
                Item {
                    visible: card.ink
                    implicitWidth: 96
                    implicitHeight: 96
                    Rectangle {
                        id: body
                        anchors.centerIn: parent
                        width: 52; height: 82
                        color: "transparent"
                        border.width: 2
                        border.color: Kit.ink
                        Rectangle {
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 5 }
                            height: (parent.height - 10) * root.pct
                            color: root.role === "error" ? Kit.c.colError : Kit.ink
                            Behavior on height { NumberAnimation { duration: Kit.slow; easing.type: Easing.OutCubic } }
                        }
                    }
                    Rectangle { anchors.horizontalCenter: body.horizontalCenter; anchors.bottom: body.top; width: 20; height: 5; color: Kit.ink }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 2
                    MorphText {
                        text: Battery.available ? `${Math.round(root.pct * 100)}%` : "—"
                        font.family: card.ink ? Kit.fontMono : Kit.fontNum
                        font.pixelSize: 40
                        font.weight: card.ink ? Font.Bold : Font.DemiBold
                        color: card.ink ? Kit.ink : Kit.text
                    }
                    MorphText {
                        Layout.fillWidth: true
                        text: card.ink ? root.status.toLowerCase() : root.status
                        font.family: card.ink ? Kit.fontMono : Kit.fontUi
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: card.ink ? Kit.ink : Kit.subtext
                        wrapMode: Text.Wrap
                    }
                    KitText {
                        visible: Battery.health > 0
                        text: Translation.tr("Health %1%").arg(Math.round(Battery.health)) // as the Dashboard
                        font.family: card.ink ? Kit.fontMono : Kit.fontUi
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: card.ink ? Kit.ink : Kit.subtext
                    }
                }
            }
        }
    }
    Component {
        id: cookieLayout
        ChargeShape { live: root.live }
    }

}
