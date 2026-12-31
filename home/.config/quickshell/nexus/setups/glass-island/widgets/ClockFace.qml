// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/iris/widgets/IrisClockFace.qml).
import QtQuick
import Quickshell
import qs.services
import ".."

Face {
    id: root
    padding: small ? 10 : 16
    readonly property date now: ticking ? clock.date : DateTime.now
    readonly property bool ticking: live
    SystemClock { id: clock; enabled: root.live; precision: SystemClock.Seconds }
    Dial {
        id: dial
        look: root.look
        width: parent.height; height: width
        time: root.now
        seconds: root.live
        caption: root.small ? Qt.locale().toString(root.now, "ddd d") : ""
    }
    Item {
        visible: !root.small
        anchors { left: dial.right; leftMargin: 20; right: parent.right; top: parent.top; bottom: parent.bottom }
        Label { id: day; look: root.look; y: -6; text: root.now.getDate(); size: 46; font.letterSpacing: -1; font.weight: Font.Medium }
        Label {
            look: root.look
            anchors { left: day.right; leftMargin: 7; right: parent.right; baseline: day.baseline }
            text: root.look.cap(Qt.locale().standaloneMonthName(root.now.getMonth()))
            size: 16
            fontSizeMode: Text.HorizontalFit
            minimumPixelSize: 10
            color: root.look.second
        }
        Row {
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: -3 }
            Repeater {
                model: 7
                Item {
                    id: cell
                    required property int index
                    readonly property int day: (index + DateTime.calendarLocale.firstDayOfWeek) % 7
                    readonly property bool today: day === root.now.getDay()
                    width: parent.width / 7; height: 22
                    Rectangle { anchors.centerIn: parent; width: 22; height: 22; radius: 11; color: root.look.accent; visible: cell.today }
                    Label {
                        look: root.look
                        anchors.centerIn: parent
                        text: DateTime.dayLetters(cell.day, 2)
                        size: 11
                        color: cell.today ? root.look.overAccent : cell.day % 6 === 0 ? root.look.third : root.look.second
                        font.weight: cell.today ? Font.Bold : Font.Medium
                    }
                }
            }
        }
    }
}
