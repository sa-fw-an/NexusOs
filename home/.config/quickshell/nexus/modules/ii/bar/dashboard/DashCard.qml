import qs.services.dashboard
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.motion
import QtQuick
import QtQuick.Effects

// NexusOS dashboard card = the shared card token (Settings group): radius 12, surfaceContainer, 1 px colCardBorder.
Rectangle {
    id: root
    property string title: ""
    property real pad: 16
    property real titleX: root.pad // a card whose content is a list has a small pad; its title still lines up with its neighbours
    property int order: -1 // place in the tab; the cards arrive together with the panel, not one after another
    default property alias content: inner.data
    readonly property real contentTop: root.title !== "" ? 40 : root.pad
    radius: Appearance.rounding.card
    color: Appearance.style.pixelCorners ? "transparent" : Appearance.colors.colCard
    border.width: Appearance.style.pixelCorners ? 0 : Appearance.style.border
    border.color: Appearance.colors.colCardBorder

    // style decor, drawn OUTSIDE the card so it never covers content (a z:-1 child was painted over the fill):
    // hard offset shadow (Ink / Pixel) = right + bottom strips; glow (Glass) = a soft accent ring
    Rectangle {
        visible: Appearance.style.shadow === "hard"
        x: parent.width; y: Appearance.style.shadowOffset
        width: Appearance.style.shadowOffset; height: parent.height
        color: Appearance.colors.colShadow
    }
    Rectangle {
        visible: Appearance.style.shadow === "hard"
        x: Appearance.style.shadowOffset; y: parent.height
        width: parent.width - Appearance.style.shadowOffset; height: Appearance.style.shadowOffset
        color: Appearance.colors.colShadow
    }
    Rectangle {
        visible: Appearance.style.shadow === "glow"
        anchors.fill: parent
        anchors.margins: -2
        radius: parent.radius + 2
        color: "transparent"
        border.width: 2
        border.color: Qt.alpha(Appearance.colors.colPrimary, 0.22)
    }

    // style signature decor (Appearance.style): Pastel soft drop shadow, Pixel notched 2 px corners
    RectangularShadow {
        z: -2
        anchors.fill: parent
        visible: Appearance.style.softShadow
        radius: parent.radius
        blur: 22
        offset.y: 6
        spread: 0
        color: Qt.alpha(Appearance.m3colors.m3shadow, Appearance.m3colors.darkmode ? 0.5 : 0.2)
        cached: true
    }
    Item {
        z: -1
        anchors.fill: parent
        visible: Appearance.style.pixelCorners
        readonly property color fill: Appearance.colors.colCard
        readonly property color line: Appearance.colors.colCardBorder
        Rectangle { x: 2; y: 0; width: parent.width - 4; height: parent.height; color: parent.fill }
        Rectangle { x: 0; y: 2; width: parent.width; height: parent.height - 4; color: parent.fill }
        Rectangle { x: 2; y: 0; width: parent.width - 4; height: 2; color: parent.line }
        Rectangle { x: 2; y: parent.height - 2; width: parent.width - 4; height: 2; color: parent.line }
        Rectangle { x: 0; y: 2; width: 2; height: parent.height - 4; color: parent.line }
        Rectangle { x: parent.width - 2; y: 2; width: 2; height: parent.height - 4; color: parent.line }
    }
    // Pixel style: scanline grain (1 px line every 3 px, tiled; no per-frame cost)
    Image {
        anchors.fill: parent
        anchors.margins: parent.border.width
        visible: Appearance.style.scanlines
        fillMode: Image.Tile
        opacity: 0.07
        smooth: false
        source: visible ? "data:image/svg+xml;utf8,<svg xmlns='http://www.w3.org/2000/svg' width='4' height='3'><rect width='4' height='1' fill='%23" + (Appearance.m3colors.darkmode ? "ffffff" : "000000") + "'/></svg>" : ""
    }
    StyledText {
        visible: root.title !== ""
        // Terminal (boxFrames): btop-style title on the top border in the accent colour
        x: Appearance.style.boxFrames ? 10 : root.titleX
        y: Appearance.style.boxFrames ? -height / 2 : 14
        text: Appearance.style.boxFrames ? `┤ ${root.title.toLowerCase()} ├` : root.title
        color: Appearance.style.boxFrames ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer1
        font.family: Appearance.style.boxFrames ? Appearance.font.family.monospace : defaultFont
        Binding on font.weight { when: Appearance.style.boldHeadings; value: Font.Bold }
        Binding on font.family { when: Appearance.style.headingFont.length > 0; value: Appearance.style.headingFont }
        Binding on font.capitalization { when: Appearance.style.headingFont.length > 0; value: Font.AllUppercase }
        Rectangle { z: -1; anchors.fill: parent; visible: Appearance.style.boxFrames; color: root.color }
        font.pixelSize: Appearance.font.pixelSize.smallie
        font.weight: Font.DemiBold
    }
    Item {
        id: inner
        anchors {
            fill: parent
            topMargin: root.contentTop
            leftMargin: root.pad
            rightMargin: root.pad
            bottomMargin: root.pad
        }
    }
}
