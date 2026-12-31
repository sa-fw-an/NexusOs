pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import QtQuick
import QtQuick.Layouts

ColumnLayout {
    id: clockColumn
    spacing: 4

    property bool isVertical: Config.options.background.widgets.clock.digital.vertical
    property color colText: Appearance.colors.colOnSecondaryContainer
    property var textHorizontalAlignment: Text.AlignHCenter

    // Time
    ClockText {
        id: timeTextTop
        text: clockColumn.isVertical ? (/ap/i.test(Config.options.time.format) ? DateTime.time.split(":")[0] : DateTime.time.split(":")[0].padStart(2, "0")) : DateTime.clockTime
        animateChange: Config.options.background.widgets.clock.digital.animateChange && !DateTime.showSeconds // it would fade every second
        color: clockColumn.colText
        horizontalAlignment: Text.AlignHCenter
        font {
            pixelSize: Config.options.background.widgets.clock.digital.font.size
            weight: Config.options.background.widgets.clock.digital.font.weight
            family: Config.options.background.widgets.clock.digital.font.family
            features: ({ "tnum": 1 })
            letterSpacing: Config.options.background.widgets.clock.digital.font.family === Appearance.font.family.expressive ? Appearance.font.digitSpacing(Config.options.background.widgets.clock.digital.font.size) : 0
            variableAxes: ({
                    "wdth": Config.options.background.widgets.clock.digital.font.width,
                    "ROND": Config.options.background.widgets.clock.digital.font.roundness
                })
        }
    }

    LowerPair { above: timeTextTop; alignment: clockColumn.textHorizontalAlignment; active: clockColumn.isVertical; digits: DateTime.time.split(":")[1].split(" ")[0].padStart(2, "0") }
    LowerPair { above: timeTextTop; alignment: clockColumn.textHorizontalAlignment; active: clockColumn.isVertical && DateTime.showSeconds; digits: DateTime.seconds }

    // Date
    ClockText {
        visible: Config.options.background.widgets.clock.digital.showDate
        Layout.topMargin: -20
        Layout.fillWidth: true
        text: DateTime.longDate
        color: clockColumn.colText
        horizontalAlignment: clockColumn.textHorizontalAlignment
    }

    // Quote
    ClockText {
        visible: Config.options.background.widgets.clock.quote.enable && Config.options.background.widgets.clock.quote.text.length > 0
        font.pixelSize: Appearance.font.pixelSize.normal
        text: Config.options.background.widgets.clock.quote.text
        animateChange: false
        color: clockColumn.colText
        horizontalAlignment: clockColumn.textHorizontalAlignment
    }
}
