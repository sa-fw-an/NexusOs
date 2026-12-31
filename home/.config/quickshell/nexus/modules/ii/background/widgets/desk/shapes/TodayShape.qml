import QtQuick
import QtQuick.Shapes
import qs.modules.common.effects
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.events
import qs.modules.ii.background.widgets.kit

// Today in the clock's language: the month on a rounded-square Material shape (secondary container),
// today in a primary cookie, week starting on the locale's first day; the next three to-dos ride
// below in a pill.
Item {
    id: td
    property string skin: "cookie"
    property bool live: true
    readonly property date now: DateTime.clock.date
    readonly property int year: now.getFullYear()
    readonly property int month: now.getMonth()
    readonly property int today: now.getDate()
    readonly property int weekStart: DateTime.calendarLocale.firstDayOfWeek % 7          // 0 = Sunday
    readonly property int lead: (new Date(year, month, 1).getDay() - weekStart + 7) % 7
    readonly property int daysInMonth: new Date(year, month + 1, 0).getDate()
    readonly property var cells: {
        const a = [];
        for (let i = 0; i < lead; i++) a.push(0);
        for (let d = 1; d <= daysInMonth; d++) a.push(d);
        while (a.length % 7) a.push(0);
        return a;
    }
    readonly property var dayNames: { const n = []; for (let i = 0; i < 7; i++) n.push(DateTime.calendarLocale.dayName((weekStart + i) % 7, Locale.NarrowFormat)); return n; }
    readonly property var todos: Todo.list.filter(x => !x.done).slice(0, 3)
    implicitWidth: 284
    implicitHeight: 290 + (todos.length > 0 ? todoPill.height + 10 : 0)

    property int popTick: 0
    function enter() { pop.restart(); popTick++; }
    function pulse() {}
    SequentialAnimation {
        id: pop
        PropertyAction { target: plateShadow; property: "scale"; value: 0.85 }
        PropertyAction { target: td; property: "opacity"; value: 0 }
        ParallelAnimation {
            NumberAnimation { target: td; property: "opacity"; to: 1; duration: Appearance.animation.motion.effect(260); easing.type: Easing.OutCubic }
            NumberAnimation { target: plateShadow; property: "scale"; to: 1; duration: Appearance.animation.motion.scaled(320); easing.type: Easing.OutBack; easing.overshoot: 1.3 }
        }
    }

    // squircle (superellipse n=4) with the clock's sine edge: 22 gentle waves, 1.6 px deep. Static path.
    Shape {
        id: plate
        visible: false
        width: 284; height: 284
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: Kit.c.colSecondaryContainer
            strokeWidth: 0
            PathPolyline {
                path: {
                    const pts = [], N = 360, a = 139, n = 4, waves = 22, amp = 1.6;
                    for (let i = 0; i <= N; i++) {
                        const t = i / N * Math.PI * 2, ct = Math.cos(t), st = Math.sin(t);
                        const r = 1 + amp / a * Math.sin(waves * t);
                        pts.push(Qt.point(142 + r * a * Math.sign(ct) * Math.pow(Math.abs(ct), 2 / n),
                                          142 + r * a * Math.sign(st) * Math.pow(Math.abs(st), 2 / n)));
                    }
                    return pts;
                }
            }
        }
    }
    StyledDropShadow { id: plateShadow; target: plate }

    Column {
        x: 24; y: 22
        width: 236
        spacing: 6
        KitText {
            text: Qt.locale().standaloneMonthName(td.month)
            font.family: Appearance.font.family.expressive
            font.pixelSize: 22
            font.weight: Font.Black
            color: Kit.c.colOnSecondaryContainer
        }
        Grid {
            columns: 7
            columnSpacing: 0
            rowSpacing: 0
            Repeater {
                model: td.dayNames
                delegate: KitText {
                    required property var modelData
                    width: 236 / 7; height: 24
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: modelData
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.weight: Font.Bold
                    color: Kit.c.colOnSecondaryContainer
                }
            }
            Repeater {
                model: td.cells
                delegate: Item {
                    id: cell
                    required property var modelData
                    width: 236 / 7; height: 31
                    readonly property bool isToday: modelData === td.today
                    MaterialShape {
                        id: mark
                        visible: cell.isToday
                        anchors.centerIn: parent
                        implicitSize: 32
                        shape: MaterialShape.Shape.Cookie9Sided
                        color: Kit.c.colPrimary
                        property int tick: td.popTick
                        onTickChanged: popA.restart()
                        NumberAnimation on scale { id: popA; running: false; from: 0; to: 1; duration: Appearance.animation.motion.scaled(360); easing.type: Easing.OutBack; easing.overshoot: 2 }
                    }
                    KitText {
                        anchors.centerIn: parent
                        visible: cell.modelData > 0
                        text: cell.modelData
                        font.family: Appearance.font.family.expressive
                        font.pixelSize: 14
                        font.weight: cell.isToday ? Font.Black : Font.Medium
                        color: cell.isToday ? Kit.c.colOnPrimary : Kit.c.colOnSecondaryContainer
                    }
                    EventDots {
                        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 1 }
                        date: new Date(td.year, td.month, cell.modelData, 12) // noon: a day can lack its midnight
                        shown: cell.modelData > 0 && !cell.isToday
                        ink: Kit.c.colOnSecondaryContainer
                    }
                }
            }
        }
    }

    Rectangle {
        id: todoPill
        visible: td.todos.length > 0
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: Math.min(td.width, todoCol.implicitWidth + 32)
        height: todoCol.implicitHeight + 16
        radius: Appearance.style.radius(18)
        color: Kit.c.colPrimaryContainer
        layer.enabled: true
        layer.effect: DropShadow { radius: 8; samples: 17; color: Kit.c.colShadow; transparentBorder: true }
        Column {
            id: todoCol
            anchors.centerIn: parent
            spacing: 2
            Repeater {
                model: td.todos
                delegate: Row {
                    required property var modelData
                    spacing: 6
                    KitIcon { text: "radio_button_unchecked"; iconSize: 14; fill: 0; color: Kit.c.colOnPrimaryContainer; anchors.verticalCenter: parent.verticalCenter }
                    KitText { text: modelData.content; width: Math.min(implicitWidth, td.width - 64); elide: Text.ElideRight; font.pixelSize: Appearance.font.pixelSize.smaller; color: Kit.c.colOnPrimaryContainer }
                }
            }
        }
    }
}
