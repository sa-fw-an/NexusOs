import QtQuick
import QtQuick.Effects
import qs.modules.common

// NexusOS card: the one surface every panel uses for grouped content (same as a Settings group).
// Opaque surfaceContainer, radius Appearance.rounding.card (12), 1 px Appearance.colors.colCardBorder, no shadow.
Rectangle {
    radius: Appearance.rounding.card
    color: Appearance.style.pixelCorners ? "transparent" : Appearance.colors.colCard
    border.width: Appearance.style.pixelCorners ? 0 : Appearance.style.border // style token (default 1)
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
    // only when the style has it: Qt (6.12) never frees a RectangularShadow, and there is a card in every settings group
    Loader {
        z: -2
        anchors.fill: parent
        active: Appearance.style.softShadow
        sourceComponent: RectangularShadow {
            radius: parent?.parent?.radius ?? 0
            blur: 22
            offset.y: 6
            spread: 0
            color: Qt.alpha(Appearance.m3colors.m3shadow, Appearance.m3colors.darkmode ? 0.5 : 0.2)
            cached: true
        }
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
}
