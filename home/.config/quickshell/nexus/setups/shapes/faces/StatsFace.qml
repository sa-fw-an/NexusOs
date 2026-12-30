// From end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), modules/ii/background/widgets/resources/ResourcesWidget.qml
import QtQuick
import qs.services
import qs.services.core
import qs.modules.common
import qs.modules.common.widgets

// Processor, memory and battery (swap without one): m side by side, l below each other, s the first two in short
Item {
    id: root
    property string size: "m"
    property bool live: true
    property bool preview: false
    readonly property bool small: root.size === "s"
    ServiceRef { service: ResourceUsage; active: root.live && !root.preview }

    component Reading: Card {
        id: tile
        property string icon: ""
        property string value: ""
        property string label: ""
        property var shape: MaterialShape.Shape.Gem
        property color shapeColor: Appearance.colors.colPrimary
        property color shapeInk: Appearance.colors.colOnPrimary
        property color ink: Appearance.colors.colOnPrimaryContainer
        width: root.size === "m" ? (root.width - 32) / 3 : root.width
        height: root.size === "m" ? root.height : root.small ? (root.height - 16) / 2 : (root.height - 32) / 3
        radius: root.small ? Appearance.rounding.large : Appearance.rounding.verylarge

        MaterialShapeWrappedMaterialSymbol {
            anchors { right: parent.right; top: parent.top; margins: root.small ? 14 : 16 }
            shape: tile.shape
            color: tile.shapeColor
            colSymbol: tile.shapeInk
            text: tile.icon
            iconSize: 24
            padding: root.small ? 10 : 9
        }
        Column {
            anchors { left: parent.left; leftMargin: 18; bottom: parent.bottom; bottomMargin: root.small ? 11 : 15 }
            spacing: root.small ? -2 : 0
            StyledText { text: tile.value; font.pixelSize: Appearance.cardPx(root.small ? 22 : 28); font.weight: Font.Bold; color: tile.ink }
            StyledText { text: tile.label; font.pixelSize: Appearance.cardPx(root.small ? 13 : 16); color: tile.ink; opacity: 0.75 }
        }
    }

    Reading { icon: "planner_review"; value: ResourceUsage.cpuText; label: Translation.tr("CPU") }
    Reading {
        x: root.size === "m" ? width + 16 : 0
        y: root.size === "m" ? 0 : height + 16
        icon: "memory"
        value: ResourceUsage.memoryText
        label: Translation.tr("RAM")
        shape: MaterialShape.Shape.Cookie4Sided
        color: Appearance.colors.colSecondaryContainer
        shapeColor: Appearance.colors.colSecondary
        shapeInk: Appearance.colors.colOnSecondary
        ink: Appearance.colors.colOnSecondaryContainer
    }
    Reading {
        visible: !root.small
        x: root.size === "m" ? 2 * (width + 16) : 0
        y: root.size === "m" ? 0 : 2 * (height + 16)
        icon: Battery.available ? (Battery.isCharging ? "bolt" : Battery.onAc ? "power" : Icons.getBatteryIcon(Math.round(Battery.percentage * 100))) : "swap_horiz"
        value: Battery.available ? `${Math.round(Battery.percentage * 100)}%` : ResourceUsage.percentText(ResourceUsage.swapUsedPercentage, ResourceUsage.ready)
        label: Battery.available ? Translation.tr("Battery") : Translation.tr("Swap")
        shape: MaterialShape.Shape.Cookie12Sided
        color: Appearance.colors.colTertiaryContainer
        shapeColor: Appearance.colors.colTertiary
        shapeInk: Appearance.colors.colOnTertiary
        ink: Appearance.colors.colOnTertiaryContainer
    }
}
