import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ii.background.widgets
import qs.modules.ii.background.widgets.kit
import qs.modules.ii.background.widgets.desk.cookie

// Big Time in the clock's language: a 12-sided sine-cookie (the clock's own body) with the hours
// stacked over the minutes in the clock's bubble font, each digit morphing on its own; day and
// weekday ride the rim as the clock's date bubbles (dropped when the Today widget shows the date).
Item {
    id: t
    property string skin: "cookie"
    property bool live: true
    readonly property date now: DateTime.clock.date
    readonly property bool twelve: (Config.options?.time.format ?? "hh:mm").toLowerCase().includes("ap")
    readonly property string hh: { let h = now.getHours(); if (twelve) { h = h % 12; if (h === 0) h = 12; } return (!twelve && h < 10 ? "0" : "") + h; } // pad only in 24-hour mode
    readonly property string mm: Qt.formatTime(now, "mm")
    readonly property bool showDate: !WidgetRegistry.hasType("today")
    implicitWidth: 248
    implicitHeight: 248

    function enter() { core.enterAt(0); hours.enterAt(1); mins.enterAt(2); dayB.enterAt(3); wdB.enterAt(4); }
    function pulse() {}

    Blob {
        id: core
        anchors.centerIn: parent
        size: 224
        sides: 12
        value: 0.1
        numeral: ""
        live: t.live
    }
    Column {
        anchors.centerIn: core
        spacing: -26
        BigDigits { id: hours; anchors.horizontalCenter: parent.horizontalCenter; text: t.hh; tint: Kit.c.colOnPrimaryContainer; big: 92 }
        BigDigits { id: mins; anchors.horizontalCenter: parent.horizontalCenter; text: t.mm; tint: Kit.c.colPrimary; big: 92 }
    }
    OrbitPlace { cx: core.x + 112; cy: core.y + 112; radius: 104; angle: 225
        visible: t.showDate
        RimBubble { id: dayB; clickable: false; size: 58; shape: MaterialShape.Shape.Pentagon
            label: Qt.formatDate(t.now, "d")
            fill: Kit.c.colTertiaryContainer; inkColor: Kit.c.colOnTertiaryContainer
            tip: Qt.formatDate(t.now, "MMMM d") } }
    OrbitPlace { cx: core.x + 112; cy: core.y + 112; radius: 104; angle: 45
        visible: t.showDate
        RimBubble { id: wdB; clickable: false; size: 58; shape: MaterialShape.Shape.Pill
            label: Qt.formatDate(t.now, "ddd")
            fill: Kit.c.colSecondaryContainer; inkColor: Kit.c.colOnSecondaryContainer } }
}
