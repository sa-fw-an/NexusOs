import QtQuick
import QtQuick.Effects
import qs.modules.common

RectangularShadow {
    required property var target
    anchors.fill: target
    radius: target.radius
    // NexusOS style shadow (Appearance.style.shadow): soft (default) | hard (Ink / Pixel: no blur, offset) |
    // glow (Glass: accent halo) | none (Terminal)
    readonly property string kind: Appearance.style.shadow
    blur: kind === "hard" ? 0 : kind === "glow" ? 1.6 * Appearance.sizes.elevationMargin : 0.9 * Appearance.sizes.elevationMargin
    offset: kind === "hard" ? Qt.vector2d(Appearance.style.shadowOffset, Appearance.style.shadowOffset) : kind === "glow" ? Qt.vector2d(0.0, 0.0) : Qt.vector2d(0.0, 1.0)
    spread: kind === "hard" ? 0 : 1
    color: kind === "none" ? "transparent" : Appearance.colors.colShadow
    cached: true
}
