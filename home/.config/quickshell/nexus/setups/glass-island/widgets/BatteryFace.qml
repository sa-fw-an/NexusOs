// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/iris/widgets/IrisBatteryFace.qml).
import QtQuick
import QtQuick.Shapes
import qs.services
import qs.modules.common
import ".."

Face {
    id: root
    readonly property real level: Battery.available ? Battery.percentage : 0
    readonly property color tone: Battery.isLowAndNotCharging ? look.danger : look.accent
    readonly property real rest: Battery.isCharging ? Battery.timeToFull : Battery.onAc ? 0 : Battery.timeToEmpty
    Item {
        id: ring
        width: root.small ? 88 : parent.height
        height: width
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath { strokeColor: root.look.fill; strokeWidth: 9; fillColor: "transparent"; PathAngleArc { centerX: ring.width / 2; centerY: centerX; radiusX: ring.width / 2 - 5; radiusY: radiusX; sweepAngle: 360 } }
            ShapePath { strokeColor: root.tone; strokeWidth: 9; capStyle: ShapePath.RoundCap; fillColor: "transparent"; PathAngleArc { centerX: ring.width / 2; centerY: centerX; radiusX: ring.width / 2 - 5; radiusY: radiusX; startAngle: -90; sweepAngle: 360 * root.level } }
        }
        Symbol { look: root.look; anchors.centerIn: parent; text: Battery.onAc ? "bolt" : Icons.getBatteryIcon(Math.round(root.level * 100)); size: 26; fill: 1; color: root.tone }
    }
    Column {
        x: root.small ? 0 : ring.width + 18
        y: root.small ? parent.height - height + 3 : (parent.height - height) / 2
        width: parent.width - x
        Label { look: root.look; width: parent.width; text: Battery.available ? `${Math.round(root.level * 100)}%` : Translation.tr("No battery"); size: root.small ? 22 : Battery.available ? 40 : 18 }
        Label { visible: !root.small && Battery.available; look: root.look; width: parent.width; text: Battery.isFull ? Translation.tr("Full") : Battery.isCharging ? Translation.tr("Charging") : Battery.onAc ? Translation.tr("Plugged in") : Translation.tr("On battery"); size: 14; font.weight: Font.DemiBold }
        Label { visible: !root.small && Battery.available && root.rest > 0; look: root.look; width: parent.width; text: (Battery.isCharging ? Translation.tr("Full in %1") : Translation.tr("%1 left")).arg(DateTime.formatDuration(root.rest, true)); size: 12.5; color: root.look.second }
    }
}
