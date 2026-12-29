// From caelestia-desktop-hud, modules/background/Background.qml (GPL-3.0): the soft shadow and the darker ground under the text.
import QtQuick
import QtQuick.Effects
import qs.modules.common
import qs.modules.common.motion
import "."

// Text straight on the wallpaper. What keeps it readable on any picture: a wide soft cloud of the background colour that
// has no edge to see, and a close shadow round the letters. `heading` adds the small capitals and the thin rule.
Item {
    id: root
    property string size: "m"
    property bool live: true
    property bool preview: false
    property string heading: ""
    property real unit: 1 // the lock screen is drawn to the size of the screen
    property real textScale: Math.min(1.25, Appearance.fontScale)
    default property alias content: body.data
    readonly property alias body: body
    function enter(): void { if (!Appearance.reduceMotion) appear.restart(); }
    Anim { id: appear; target: root; property: "opacity"; from: 0; to: 1; type: Anim.SlowEffects; baseDuration: 500 }

    RectangularShadow {
        anchors.fill: parent
        anchors.margins: -30
        radius: 70
        blur: 90
        color: Qt.alpha(Appearance.m3colors.m3background, Appearance.m3colors.darkmode ? 0.5 : 0.55)
    }
    Item {
        anchors.fill: parent
        layer.enabled: true
        layer.effect: MultiEffect {
            shadowEnabled: true
            shadowColor: Appearance.m3colors.darkmode ? Qt.rgba(0, 0, 0, 0.9) : Qt.alpha(Appearance.m3colors.m3background, 0.9)
            shadowVerticalOffset: Appearance.m3colors.darkmode ? 1 : 0
            shadowBlur: 0.45
        }
        Words {
            id: title
            visible: root.heading !== ""
            text: root.heading.toUpperCase()
            color: Appearance.m3colors.m3primary
            font { pixelSize: Math.round(12 * root.unit * root.textScale); weight: Font.Bold; letterSpacing: 2.4 * root.unit }
        }
        Rectangle {
            visible: title.visible
            y: Math.round(20 * root.unit)
            width: parent.width
            height: 1
            color: Qt.alpha(Appearance.m3colors.m3primary, 0.35)
        }
        Item {
            id: body
            y: title.visible ? Math.round(35 * root.unit) : 0
            width: parent.width
            height: parent.height - y
        }
    }
}
