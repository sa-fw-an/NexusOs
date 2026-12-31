// From end4-pC (https://github.com/pctrade/end4-pC, GPL-3.0), modules/ii/background/widgets/calendar/CalendarWidget.qml
import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.events

// s: the day, m: this week, l: the month with arrows
Card {
    id: root
    property string size: "m"
    property bool live: true
    property bool preview: false
    readonly property color ink: Appearance.colors.colOnPrimaryContainer
    readonly property date today: DateTime.now
    readonly property var locale: DateTime.calendarLocale
    property int shift: 0
    readonly property date month: new Date(root.today.getFullYear(), root.today.getMonth() + root.shift, 1)
    onSizeChanged: root.shift = 0

    // [{ date, day, inside, today }] from the first day of the week on
    function days(from: date, count: int): var {
        const out = [];
        for (let i = 0; i < count; i++) {
            const d = new Date(from.getFullYear(), from.getMonth(), from.getDate() + i, 12); // noon: a day can lack its midnight
            out.push({ date: d, day: d.getDate(), inside: d.getMonth() === root.month.getMonth(), today: d.toDateString() === root.today.toDateString() });
        }
        return out;
    }
    function weekStart(d: date): date {
        return new Date(d.getFullYear(), d.getMonth(), d.getDate() - (d.getDay() - root.locale.firstDayOfWeek + 7) % 7, 12);
    }
    readonly property var names: [0, 1, 2, 3, 4, 5, 6].map(i => DateTime.dayLetters((root.locale.firstDayOfWeek + i) % 7, 2, root.locale))

    component Word: StyledText { shouldUseNumberFont: false; color: root.ink }
    component Cell: Item {
        required property var modelData
        property real cell: 32
        height: cell
        Rectangle { anchors.centerIn: parent; width: parent.cell; height: width; radius: width / 2; visible: parent.modelData.today; color: Appearance.colors.colPrimary }
        StyledText {
            anchors.centerIn: parent
            text: parent.modelData.day
            font.pixelSize: Appearance.cardPx(14)
            font.weight: parent.modelData.today ? Font.Bold : Font.Normal
            color: parent.modelData.today ? Appearance.colors.colOnPrimary : root.ink
            opacity: parent.modelData.inside || parent.modelData.today ? 1 : 0.45
        }
        EventDots {
            anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter; verticalCenterOffset: parent.cell * 0.37 }
            date: parent.modelData.date
            dot: 3
            ink: parent.modelData.today ? Appearance.colors.colOnPrimary : root.ink
        }
    }
    component Names: Row {
        id: names
        Repeater {
            model: root.names
            Word { required property string modelData; width: names.width / 7; horizontalAlignment: Text.AlignHCenter; text: modelData; font.pixelSize: Appearance.cardPx(13); font.weight: Font.Bold; opacity: 0.9 }
        }
    }

    Item {
        anchors.fill: parent
        visible: root.size === "s"
        Rectangle {
            width: parent.width
            height: parent.height * 0.33
            topLeftRadius: root.radius
            topRightRadius: root.radius
            color: Appearance.colors.colPrimary
            Word { anchors.centerIn: parent; text: root.locale.toString(root.today, "MMM ddd").toUpperCase(); font.pixelSize: Appearance.cardPx(17); font.weight: Font.Bold; color: Appearance.colors.colOnPrimary }
        }
        StyledText { anchors.centerIn: parent; anchors.verticalCenterOffset: parent.height * 0.165; text: root.today.getDate(); font.pixelSize: 64; font.weight: Font.Bold; color: root.ink }
    }

    Column {
        anchors { fill: parent; margins: 16; leftMargin: 14; rightMargin: 14 }
        visible: root.size === "m"
        spacing: 16
        Rectangle {
            x: 4
            width: monthText.implicitWidth + 24
            height: 32
            radius: 16
            color: Appearance.colors.colPrimary
            Word { id: monthText; anchors.centerIn: parent; text: root.locale.toString(root.today, "MMMM yyyy"); font.pixelSize: Appearance.cardPx(16); font.weight: Font.Bold; color: Appearance.colors.colOnPrimary }
        }
        Column {
            width: parent.width
            spacing: 12
            Names { width: parent.width }
            Row {
                id: week
                width: parent.width
                Repeater { model: root.size === "m" ? root.days(root.weekStart(root.today), 7) : []; Cell { width: week.width / 7 } }
            }
        }
    }

    Column {
        anchors { fill: parent; margins: 16 }
        visible: root.size === "l"
        spacing: 10
        Item {
            width: parent.width
            height: 32
            Word { anchors.verticalCenter: parent.verticalCenter; x: 8; text: root.locale.toString(root.month, "MMMM yyyy"); font.pixelSize: Appearance.cardPx(17); font.weight: Font.DemiBold }
            Row {
                anchors.right: parent.right
                spacing: 6
                Repeater {
                    model: [{ icon: "chevron_left", by: -1, name: Translation.tr("Previous month") }, { icon: "chevron_right", by: 1, name: Translation.tr("Next month") }]
                    RippleButton {
                        required property var modelData
                        implicitWidth: 32
                        implicitHeight: 32
                        buttonRadius: 16
                        colBackgroundHover: Appearance.colors.colPrimaryContainerHover
                        Accessible.name: modelData.name
                        onClicked: root.shift += modelData.by
                        contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; text: parent.modelData.icon; iconSize: 22; color: root.ink }
                    }
                }
            }
        }
        Names { width: parent.width }
        Rectangle {
            width: parent.width
            height: parent.height - y
            radius: Appearance.rounding.large
            color: Qt.alpha(root.ink, 0.07)
            Grid {
                id: grid
                anchors { fill: parent; topMargin: 6; bottomMargin: 6 }
                columns: 7
                Repeater { model: root.size === "l" ? root.days(root.weekStart(root.month), 42) : []; Cell { width: grid.width / 7; height: grid.height / 6; cell: 30 } }
            }
        }
    }
}
