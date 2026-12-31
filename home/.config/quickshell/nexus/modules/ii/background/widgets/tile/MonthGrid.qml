import QtQuick
import qs.services
import qs.modules.common.widgets
import qs.modules.common.widgets.events
import qs.modules.ii.background.widgets.kit

// This month, today marked: a small cookie (flat) or a filled square (ink). Week start from the locale.
Item {
    id: mg
    required property Look look
    property date now: new Date()
    property bool compact: false
    property bool shown: true // the dots of the calendars; whoever hides the month says so (`visible` also changes while the widget is taken down)
    readonly property int weekStart: DateTime.calendarLocale.firstDayOfWeek % 7
    readonly property int lead: (new Date(now.getFullYear(), now.getMonth(), 1).getDay() - weekStart + 7) % 7
    readonly property int days: new Date(now.getFullYear(), now.getMonth() + 1, 0).getDate()
    readonly property int rows: Math.ceil((lead + days) / 7)
    readonly property real cw: width / 7
    readonly property real ch: height / (rows + 1)
    readonly property int fs: compact ? 11 : look.body
    Repeater {
        model: 7
        KitText {
            required property int index
            x: index * mg.cw; width: mg.cw; height: mg.ch
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: DateTime.dayLetters((mg.weekStart + index) % 7, 1, DateTime.calendarLocale)
            font.family: mg.look.font
            font.pixelSize: mg.fs
            color: mg.look.sub
        }
    }
    Loader {
        readonly property int cell: mg.lead + mg.now.getDate() - 1
        readonly property real d: Math.min(mg.cw, mg.ch) + (mg.compact ? 1 : 2)
        x: cell % 7 * mg.cw + (mg.cw - d) / 2
        y: (Math.floor(cell / 7) + 1) * mg.ch + (mg.ch - d) / 2
        width: d; height: d
        sourceComponent: mg.look.ink ? square : cookie
        Component { id: square; Rectangle { color: mg.look.accent } }
        Component { id: cookie; MaterialShape { implicitSize: parent?.d ?? 24; shape: MaterialShape.Shape.Cookie9Sided; color: mg.look.accent } }
    }
    Repeater {
        model: mg.days
        KitText {
            required property int index
            readonly property int cell: mg.lead + index
            readonly property bool today: index + 1 === mg.now.getDate()
            x: cell % 7 * mg.cw; y: (Math.floor(cell / 7) + 1) * mg.ch
            width: mg.cw; height: mg.ch
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: index + 1
            font.family: mg.look.num
            font.pixelSize: mg.fs
            font.weight: today ? Font.Bold : Font.Normal
            color: today ? mg.look.accentText : mg.look.fg
            EventDots {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: -1 }
                date: new Date(mg.now.getFullYear(), mg.now.getMonth(), parent.index + 1, 12) // noon: a day can lack its midnight
                shown: mg.shown && !parent.today
                dot: 3
                ink: mg.look.ink ? mg.look.fg : "transparent"
            }
        }
    }
}
