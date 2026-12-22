import QtQuick
import Qt5Compat.GraphicalEffects
import qs.modules.common

DropShadow {
    required property var target
    source: target
    anchors.fill: source
    // NexusOS style shadow (Appearance.style.shadow), as StyledRectangularShadow
    readonly property string kind: Appearance.style.shadow
    radius: kind === "hard" ? 0 : kind === "glow" ? 14 : 8
    horizontalOffset: kind === "hard" ? Appearance.style.shadowOffset : 0
    verticalOffset: kind === "hard" ? Appearance.style.shadowOffset : 0
    samples: radius * 2 + 1
    color: kind === "none" ? "transparent" : Appearance.colors.colShadow
    transparentBorder: true
}
