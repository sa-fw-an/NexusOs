import QtQuick
import qs.services
import qs.modules.common
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.desk.shapes

// Time in large digits with the date. S: stacked; M: digits left, date right.
DeskWidget {
    id: root
    type: "bigTime"
    icon: "schedule"
    title: Translation.tr("Time")
    header: false

    readonly property date now: DateTime.clock.date
    readonly property bool twelve: (Config.options?.time.format ?? "hh:mm").toLowerCase().includes("ap")
    readonly property string hh: {
        const h = now.getHours();
        return twelve ? `${h % 12 || 12}` : `${h}`.padStart(2, "0");
    }
    readonly property string time: `${hh}:${Qt.formatTime(now, DateTime.showSeconds ? "mm:ss" : "mm")}`
    readonly property real fit: DateTime.showSeconds ? 0.62 : 1 // eight figures where there were five

    cookie: Component { BigTimeShape {} }
    body: Component {
        Item {
            MorphText {
                id: digits
                anchors.left: parent.left
                anchors.leftMargin: root.small ? 0 : 2
                anchors.verticalCenter: parent.verticalCenter
                text: root.time
                font.family: root.look.num
                font.pixelSize: Math.round((root.small ? (root.look.ink ? 40 : 42) : root.look.ink ? 72 : 68) * root.fit)
                font.weight: root.look.ink ? Font.Bold : Font.DemiBold
                font.features: ({ "tnum": 1 })
                color: root.look.fg
            }
            KitText {
                x: 0
                anchors.right: parent.right
                horizontalAlignment: root.small ? Text.AlignLeft : Text.AlignRight
                width: parent.width
                y: root.small ? 0 : parent.height / 2 - height - 1
                text: Qt.locale().toString(root.now, "dddd")
                font.family: root.look.font
                font.pixelSize: root.look.body
                font.weight: Font.Medium
                color: root.look.accent
            }
            KitText {
                anchors.right: parent.right
                width: parent.width
                horizontalAlignment: root.small ? Text.AlignLeft : Text.AlignRight
                y: root.small ? parent.height - height : parent.height / 2 + 1
                text: Qt.locale().toString(root.now, root.small ? "d MMMM" : "d MMM")
                font.family: root.look.font
                font.pixelSize: root.look.body
                color: root.look.sub
            }
        }
    }
}
