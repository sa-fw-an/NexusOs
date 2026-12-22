import QtQuick
import QtQuick.Layouts
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.desk.shapes

// Today: this month with today in a cookie, plus the next three open to-dos from the sidebar list.
DeskWidget {
    id: root

    readonly property date now: DateTime.clock.date
    readonly property int year: now.getFullYear()
    readonly property int month: now.getMonth()
    readonly property int today: now.getDate()
    readonly property int weekStart: Qt.locale().firstDayOfWeek % 7   // 0 = Sunday, from the locale
    readonly property int firstDow: (new Date(year, month, 1).getDay() - weekStart + 7) % 7
    readonly property int daysInMonth: new Date(year, month + 1, 0).getDate()
    readonly property var cells: {
        const a = [];
        for (let i = 0; i < firstDow; i++) a.push(0);
        for (let d = 1; d <= daysInMonth; d++) a.push(d);
        while (a.length % 7) a.push(0);
        return a;
    }
    readonly property var todos: Todo.list.filter(t => !t.done).slice(0, 3)

    // Cookie skin: shapes floating on the wallpaper like the clock. Ink skin: the retro card.
    readonly property bool useCookie: root.skin !== "ink"
    Loader {
        id: layoutLoader
        sourceComponent: root.useCookie ? cookieLayout : cardLayout
        onLoaded: { root.card = item; item.skin = root.skin; if (root.live) item.enter(); }
    }
    Component {
        id: cardLayout
        HomeCard {
            id: card
            title: Translation.tr("Today")
            showHeader: false

            RowLayout {
                Layout.fillWidth: true
                Layout.bottomMargin: 6
                KitText {
                    Layout.fillWidth: true
                    text: card.ink ? Qt.formatDate(root.now, "MMMM yyyy").toLowerCase() : Qt.formatDate(root.now, "MMMM")
                    font.family: card.ink ? Kit.fontMono : Kit.fontUi
                    font.pixelSize: Appearance.font.pixelSize.larger
                    font.weight: Font.DemiBold
                    color: card.ink ? Kit.ink : Kit.text
                }
                KitText {
                    visible: !card.ink
                    text: Qt.formatDate(root.now, "yyyy")
                    font.pixelSize: Appearance.font.pixelSize.smallie
                    color: Kit.subtext
                }
            }

            GridLayout {
                Layout.fillWidth: true
                columns: 7
                rowSpacing: 2
                columnSpacing: 2
                function enterAt(i) { gridIn.restart(); }
                NumberAnimation { id: gridIn; target: todayMark; property: "scale"; from: 0; to: 1; duration: Kit.slow; easing.type: Easing.OutBack; easing.overshoot: 2 }
                Repeater {
                    model: [0, 1, 2, 3, 4, 5, 6].map(i => ["S", "M", "T", "W", "T", "F", "S"][(i + root.weekStart) % 7])
                    delegate: KitText {
                        required property var modelData
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        text: card.ink ? modelData.toLowerCase() : modelData
                        font.family: card.ink ? Kit.fontMono : Kit.fontUi
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.weight: Font.DemiBold
                        color: card.ink ? Kit.ink : Kit.subtext
                    }
                }
                Repeater {
                    model: root.cells
                    delegate: Item {
                        id: cell
                        required property var modelData
                        required property int index
                        readonly property bool isToday: modelData === root.today
                        readonly property bool weekend: index % 7 >= 5
                        Layout.fillWidth: true
                        implicitHeight: 30
                        implicitWidth: 34
                        Loader {
                            anchors.centerIn: parent
                            active: cell.isToday
                            sourceComponent: card.ink ? inkMark : cookieMark
                        }
                        KitText {
                            anchors.centerIn: parent
                            visible: cell.modelData > 0
                            text: cell.modelData
                            font.family: card.ink ? Kit.fontMono : Kit.fontNum
                            font.pixelSize: Appearance.font.pixelSize.smallie
                            font.weight: cell.isToday ? Font.Bold : Font.Normal
                            color: cell.isToday ? (card.ink ? Kit.paper : Kit.onContainer("primary"))
                                 : card.ink ? Kit.ink : (cell.weekend ? Kit.subtext : Kit.text)
                        }
                    }
                }
            }
            Item { id: todayMark; visible: false } // target for the entrance pop (applied to the marks below)
            Component { id: cookieMark; MaterialShape { implicitSize: 30; shape: MaterialShape.Shape.Cookie9Sided; color: Kit.container("primary"); scale: todayMark.scale } }
            Component { id: inkMark; Rectangle { width: 26; height: 24; color: Kit.ink; scale: todayMark.scale } }

            HomeDivider { Layout.topMargin: 10 }
            Repeater {
                model: root.todos
                delegate: HomeRow {
                    required property var modelData
                    icon: "radio_button_unchecked"
                    label: ""
                    value: modelData.content
                    skin: card.skin
                }
            }
            HomeRow {
                visible: root.todos.length === 0
                icon: "task_alt"; label: ""
                value: Translation.tr("Nothing to do")
            }
        }
    }
    Component {
        id: cookieLayout
        TodayShape { live: root.live }
    }

}
