import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import qs.modules.common.widgets.surface

// One event or reminder of CalendarEvents: its calendar's colour, the title and when; a button opens its video call.
Item {
    id: root
    required property var entry
    property var date: null          // the day it is shown under; null: the day is part of the text
    readonly property bool joins: CalendarEvents.canJoin(root.entry)
    readonly property string time: root.date ? CalendarEvents.timeText(root.entry, root.date) : CalendarEvents.soonText(root.entry)
    implicitHeight: Appearance.room(44)
    Accessible.role: Accessible.ListItem
    Accessible.name: [root.entry.title, root.time, root.entry.place].filter(x => x !== "").join(", ")

    HoverHandler { id: hover }
    Rectangle {
        id: mark
        anchors.left: parent.left
        anchors.leftMargin: Appearance.spacing.xs
        anchors.verticalCenter: parent.verticalCenter
        visible: !root.entry.reminder
        width: 4
        height: words.height - 4
        radius: Math.min(2, Appearance.rounding.full)
        color: CalendarEvents.colorOf(root.entry.cal)
    }
    MaterialSymbol {
        anchors.horizontalCenter: mark.horizontalCenter
        anchors.horizontalCenterOffset: 2
        anchors.verticalCenter: parent.verticalCenter
        visible: !!root.entry.reminder
        text: "alarm"
        iconSize: 16
        color: Appearance.colors.colOnSurfaceVariant
    }
    Column {
        id: words
        anchors { left: mark.right; leftMargin: Appearance.spacing.m; right: call.left; rightMargin: root.joins ? Appearance.spacing.xs : 0; verticalCenter: parent.verticalCenter }
        StyledText {
            id: title
            width: parent.width
            elide: Text.ElideRight
            textFormat: Text.PlainText
            shouldUseNumberFont: false
            text: root.entry.title
            color: Appearance.colors.colOnSurface
            font.pixelSize: Appearance.font.pixelSize.smallie
        }
        StyledText {
            id: detail
            width: parent.width
            elide: Text.ElideRight
            textFormat: Text.PlainText
            shouldUseNumberFont: false
            text: root.entry.place ? `${root.time} · ${root.entry.place}` : root.time
            color: Appearance.colors.colSubtext
            font.pixelSize: Appearance.font.pixelSize.smaller
        }
    }
    HeaderIconButton {
        id: call
        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        visible: root.joins
        width: visible ? 32 : 0
        height: 32
        iconSize: 18
        icon: "videocam"
        iconColor: Appearance.colors.colPrimary
        tooltip: Translation.tr("Join the video call")
        onClicked: CalendarEvents.join(root.entry)
    }
    PopupToolTip { // what was cut can be read whole
        extraVisibleCondition: hover.hovered && !call.hovered && (title.truncated || detail.truncated)
        readonly property var clipped: t => t.length > 90 ? `${t.slice(0, 89)}…` : t
        text: `${clipped(root.entry.title)}\n${clipped(detail.text)}`
    }
}
