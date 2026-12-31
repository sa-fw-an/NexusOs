// From caelestia-dots/shell, modules/dashboard/dash/Calendar.qml (GPL-3.0).
pragma ComponentBehavior: Bound
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.motion
import qs.modules.common.widgets
import qs.modules.common.widgets.events
import QtQuick

// The month. The wheel turns to another one, a middle click comes back.
Item {
    id: root
    property int months: 0 // from this month
    readonly property date today: DateTime.now
    readonly property date first: new Date(root.today.getFullYear(), root.today.getMonth() + root.months, 1)
    readonly property var locale: DateTime.calendarLocale
    readonly property int weekStart: root.locale.firstDayOfWeek % 7
    readonly property real cell: width / 7
    onVisibleChanged: if (!visible) root.months = 0

    Row {
        id: names
        y: 2
        Repeater {
            model: 7
            StyledText {
                required property int index
                width: root.cell
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: root.locale.dayName((root.weekStart + index) % 7, Locale.ShortFormat)
                font.pixelSize: Appearance.px(15)
                font.weight: Font.Medium
                color: Appearance.m3colors.m3onSurface
            }
        }
    }
    StyledText { // another month says its name
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: -8
        visible: root.months !== 0
        text: root.locale.toString(root.first, "MMMM yyyy")
        font.pixelSize: Appearance.px(12)
        color: Appearance.m3colors.m3primary
    }
    Grid {
        id: days
        y: Appearance.room(30)
        columns: 7
        Repeater {
            model: 42
            Item {
                id: day
                required property int index
                readonly property date date: new Date(root.first.getFullYear(), root.first.getMonth(), 1 - (root.first.getDay() - root.weekStart + 7) % 7 + day.index, 12) // noon: a day can lack its midnight
                readonly property bool current: day.date.toDateString() === root.today.toDateString()
                width: root.cell
                height: (root.height - days.y - (root.months !== 0 ? 6 : 0)) / 6
                Rectangle { anchors.centerIn: parent; visible: day.current; width: Appearance.room(32); height: width; radius: width / 2; color: Appearance.m3colors.m3primary }
                StyledText {
                    anchors.centerIn: parent
                    text: day.date.getDate()
                    font.pixelSize: Appearance.px(15)
                    color: day.current ? Appearance.m3colors.m3onPrimary : Appearance.m3colors.m3onSurface
                    opacity: day.current || day.date.getMonth() === root.first.getMonth() ? 1 : 0.5
                }
                EventDots { anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: Appearance.room(12) } date: day.date; shown: root.visible; dot: 3; ink: day.current ? Appearance.m3colors.m3onPrimary : "transparent" }
            }
        }
    }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.MiddleButton
        hoverEnabled: CalendarEvents.any
        readonly property var pointed: containsMouse ? days.childAt(mouseX - days.x, mouseY - days.y) : null
        readonly property var events: pointed?.date ? CalendarEvents.on(pointed.date) : []
        PopupToolTip { // what is on, on the day under the pointer
            extraVisibleCondition: parent.events.length > 0
            text: parent.events.slice(0, 6).map(e => `${CalendarEvents.timeText(e, parent.pointed?.date ?? null)}  ${e.title.length > 60 ? e.title.slice(0, 59) + "…" : e.title}`).concat(parent.events.length > 6 ? [Translation.tr("+%1 more").arg(parent.events.length - 6)] : []).join("\n")
        }
        onClicked: root.months = 0
        onWheel: event => root.months -= ScrollUtils.steps("calendar", "", event)
    }
}
