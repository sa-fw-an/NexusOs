pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick

Column {
    id: root
    property list<string> clockNumbers: DateTime.time.split(/[: ]/)
    property color color: Appearance.colors.colOnSecondaryContainer

    property bool hourMarksEnabled: Config.options.background.widgets.clock.cookie.hourMarks
    spacing: -16

    Repeater {
        model: root.clockNumbers

        delegate: StyledText {
            required property string modelData
            // pad the hour only in 24-hour mode (index 0 = hour; 12-hour shows "3", not "03")
            required property int index
            readonly property bool twelve: /[ap]m/i.test(DateTime.time)
            text: index === 0 && twelve ? modelData : modelData.padStart(2, "0")
            property bool isAmPm: !/\d/.test(text) // "3" is a number too (unpadded 12-hour hour)
            property real numberSizeWithoutGlow: isAmPm ? 26 : 68
            property real numberSizeWithGlow: isAmPm ? 20 : 40
            property real numberSize: root.hourMarksEnabled ? numberSizeWithGlow : numberSizeWithoutGlow

            anchors.horizontalCenter: root.horizontalCenter
            color: root.color
            leftPadding: font.letterSpacing // the space after the last digit, so the pair stays centred
            font {
                family: Appearance.font.family.expressive
                weight: Font.Bold
                pixelSize: numberSize
                letterSpacing: isAmPm ? 0 : Appearance.font.digitSpacing(numberSize)
            }

            Behavior on numberSize {
                animation: Appearance.animation.elementResize.numberAnimation.createObject(this)
            }
        }
    }
}
