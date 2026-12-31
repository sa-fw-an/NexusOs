pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts

// Minutes or seconds under the hours of the tall digital clock, written as the line above.
Loader {
    id: pair
    required property ClockText above
    property string digits
    property int alignment: Text.AlignHCenter
    Layout.topMargin: -40
    Layout.fillWidth: true
    visible: active
    sourceComponent: ClockText {
        text: pair.digits
        animateChange: pair.above.animateChange
        color: pair.above.color
        horizontalAlignment: pair.alignment
        font {
            pixelSize: pair.above.font.pixelSize
            weight: pair.above.font.weight
            family: pair.above.font.family
            letterSpacing: pair.above.font.letterSpacing
            features: pair.above.font.features
            variableAxes: pair.above.font.variableAxes
        }
    }
}
