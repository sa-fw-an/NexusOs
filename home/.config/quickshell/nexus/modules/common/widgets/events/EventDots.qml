import QtQuick
import qs.services

// The dots under a date: one for each calendar with something on that day, at most three.
Row {
    id: root
    property date date
    property bool shown: true
    property real dot: 4
    property color ink: "transparent" // one colour for all of them, where their own would not be seen
    spacing: Math.max(2, Math.round(root.dot / 2))
    Repeater {
        model: root.shown && CalendarEvents.any ? CalendarEvents.dots(root.date) : []
        Rectangle {
            required property color modelData
            width: root.dot
            height: root.dot
            radius: root.dot / 2
            color: root.ink.a > 0 ? root.ink : modelData
        }
    }
}
