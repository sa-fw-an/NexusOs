import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import qs.modules.ii.bar as Bar

Item {
    id: root
    property bool borderless: Config.options.bar.borderless
    property bool showDate: true
    readonly property real timeHeight: timeColumn.implicitHeight // what each half needs, shown or not (VerticalBarContent)
    readonly property real dateHeight: dateText.implicitHeight + column.spacing
    // the time is cut into parts here: read as one
    Accessible.role: Accessible.StaticText
    Accessible.name: `${DateTime.time}, ${DateTime.shortDate}`
    implicitHeight: column.implicitHeight
    implicitWidth: Appearance.sizes.verticalBarWidth

    readonly property string dateTimeString: DateTime.clockTime
    readonly property string half: { // am or pm in the user's language, "" on a 24-hour clock
        const all = root.dateTimeString.toLowerCase(), l = Qt.locale();
        const at = [l.amText, l.pmText].map(t => t.toLowerCase()).filter(t => t !== "").map(t => [all.indexOf(t), t.length]).find(x => x[0] >= 0);
        return at ? root.dateTimeString.substr(at[0], at[1]) : "";
    }
    readonly property var parts: root.dateTimeString.split(root.half || "\n").reduce((all, part, i) => all.concat(i > 0 ? [root.half] : [], part.split(/[:\s]+/)), []).filter(x => x !== "")

    Column {
        id: column
        anchors.centerIn: parent
        spacing: root.half !== "" ? 6 : 0

        Column {
            id: timeColumn
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: -4

            Repeater {
                model: root.parts
                delegate: StyledText {
                    required property string modelData
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(implicitWidth, Appearance.sizes.baseVerticalBarWidth - 2 * Appearance.spacing.xxs)
                    horizontalAlignment: Text.AlignHCenter
                    fontSizeMode: Text.HorizontalFit
                    minimumPixelSize: 9
                    font.pixelSize: modelData === root.half ? Appearance.font.pixelSize.smaller : Appearance.font.pixelSize.large
                    color: Appearance.colors.colOnLayer1
                    text: modelData.padStart(2, "0")
                }
            }
        }
        StyledText {
            id: dateText
            visible: root.showDate
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(implicitWidth, Appearance.sizes.baseVerticalBarWidth - 2 * Appearance.spacing.xxs)
            horizontalAlignment: Text.AlignHCenter
            fontSizeMode: Text.HorizontalFit // Large text: the date fits the bar instead of running out of it
            minimumPixelSize: 9
            font.pixelSize: Appearance.font.pixelSize.smallest
            color: Appearance.colors.colOnLayer1
            text: DateTime.shortDate
        }
    }

    MouseArea {
        id: mouseArea
        anchors.fill: parent
        hoverEnabled: !Config.options.bar.tooltips.clickToShow

        Bar.ClockWidgetPopup {
            hoverTarget: mouseArea
        }
    }
}
