import QtQuick
import qs.services
import qs.modules.common
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.tile
import qs.modules.ii.background.widgets.desk.shapes

// Battery. S: percent, bar, state; M adds power, health and time.
DeskWidget {
    id: root
    type: "charge"
    icon: Battery.isCharging ? "battery_android_bolt" : low ? "battery_android_alert" : Icons.getBatteryIcon(Math.round(Battery.percentage * 100))
    title: Translation.tr("Battery")

    readonly property bool have: Battery.available
    readonly property bool low: Battery.isLowAndNotCharging
    readonly property real secs: Battery.isCharging ? Battery.timeToFull : Battery.onAc ? 0 : Battery.timeToEmpty
    readonly property string stateText: !have ? Translation.tr("No battery") : Battery.isCharging ? Translation.tr("Charging")
        : Battery.chargeState === 4 ? Translation.tr("Fully charged") : Battery.onAc ? Translation.tr("Plugged in, not charging") : Translation.tr("On battery")

    cookie: Component { ChargeShape {} }
    body: Component {
        Item {
            Item {
                width: root.small ? parent.width : 128
                height: parent.height
                TileValue {
                    look: root.look
                    y: root.look.ink ? 2 : 0
                    size: root.look.display
                    value: root.have ? `${Math.round(Battery.percentage * 100)}` : "--"
                    unit: root.have ? "%" : ""
                    tint: root.low ? root.look.bad : root.look.fg
                }
                TileBar {
                    look: root.look
                    anchors.bottom: status.top
                    anchors.bottomMargin: 8
                    value: root.have ? Battery.percentage : 0
                    tint: root.low ? root.look.bad : root.look.accent
                }
                KitText {
                    id: status
                    anchors.bottom: parent.bottom
                    width: parent.width
                    elide: Text.ElideRight
                    text: root.small && root.secs > 0 ? `${root.stateText} · ${DateTime.formatDuration(root.secs, true)}` : root.stateText
                    font.family: root.look.font
                    font.pixelSize: root.look.caption
                    color: root.look.sub
                }
            }
            Column {
                visible: !root.small
                x: 152
                width: parent.width - x
                anchors.verticalCenter: parent.verticalCenter
                TileRow {
                    visible: root.secs > 0
                    look: root.look
                    implicitHeight: 32
                    label: Battery.isCharging ? Translation.tr("Full in") : Translation.tr("Time left")
                    value: DateTime.formatDuration(root.secs, true)
                }
                TileRow { look: root.look; implicitHeight: 32; label: Translation.tr("Power"); value: root.have ? `${Math.abs(Battery.energyRate).toFixed(1)} W` : "--" }
                TileRow { look: root.look; implicitHeight: 32; label: Translation.tr("Health"); value: Battery.health > 0 ? `${Math.round(Battery.health)}%` : "--" }
            }
        }
    }
}
