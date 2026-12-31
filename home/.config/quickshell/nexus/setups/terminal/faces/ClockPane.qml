// From iNiR by snowarch (https://github.com/snowarch/inir), GPL-3.0-only
// (families/ansi/modules/ClockPane.qml).
import QtQuick
import qs.services
import qs.modules.common
import ".."

Pane {
    id: root
    readonly property date now: DateTime.now
    readonly property int week: {
        const d = new Date(Date.UTC(now.getFullYear(), now.getMonth(), now.getDate()));
        d.setUTCDate(d.getUTCDate() + 4 - (d.getUTCDay() || 7));
        return Math.ceil(((d - new Date(Date.UTC(d.getUTCFullYear(), 0, 1))) / 86400000 + 1) / 7);
    }
    readonly property string half: /ap/i.test(Config.options.time.format) ? Tui.say(DateTime.hours < 12 ? Qt.locale().amText : Qt.locale().pmText) : "" // am or pm, where the clock is set so
    lit: true
    title: Tui.say(Translation.tr("Clock"))
    status: [half, cols > 20 ? Tui.say(Translation.tr("Week %1").arg(week)) : ""].filter(x => x !== "").join("  ")
    Column {
        anchors.centerIn: parent
        spacing: Math.round(Tui.ch / 2)
        Big { id: figures; scale: Math.min(1, root.cols * Tui.cw / width); anchors.horizontalCenter: parent.horizontalCenter; text: Qt.formatTime(root.now, DateTime.clockFormat).replace(/[^0-9:]/g, "").padStart(DateTime.showSeconds ? 8 : 5, "0"); size: fit(root.cols * Tui.cw, (root.rows - 2) * Tui.ch) }
        T { anchors.horizontalCenter: parent.horizontalCenter; text: Tui.say(Qt.locale().toString(root.now, root.cols < 24 ? "ddd d MMM" : "dddd d MMMM")); color: Tui.soft }
    }
}
