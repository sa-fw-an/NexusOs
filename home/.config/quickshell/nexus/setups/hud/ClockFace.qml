// From caelestia-desktop-hud, modules/background/DepthClock.qml (GPL-3.0)
import QtQuick
import qs.services
import qs.modules.common
import "."

// The date, and the time as large as the box.
Block {
    id: root
    readonly property bool twelve: /ap/i.test(Config.options.time.format)
    readonly property real unit: Math.min(root.width / 650, root.height / 250)
    Words {
        id: date
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(implicitWidth, parent.width)
        text: DateTime.calendarLocale.toString(DateTime.now, "dddd d MMMM")
        color: Appearance.m3colors.m3primary
        font { pixelSize: Math.max(16, Math.round(30 * root.unit)); weight: Font.Medium }
    }
    Words {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 28 * root.unit
        text: `${String(root.twelve ? DateTime.hours % 12 || 12 : DateTime.hours).padStart(2, "0")}:${String(DateTime.minutes).padStart(2, "0")}${DateTime.showSeconds ? ":" + DateTime.seconds : ""}`
        color: Appearance.m3colors.m3primary
        font { pixelSize: Math.round((DateTime.showSeconds ? 124 : 200) * root.unit); weight: Font.Black; features: ({ "tnum": 1 }) }
        renderType: Text.QtRendering // the native glyphs of this size are rough at the edges
    }
}
