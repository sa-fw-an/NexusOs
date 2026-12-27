import qs.modules.common
import qs.modules.common.widgets
import qs.services
import qs.services.dashboard
import qs.services.dashboard.notes
import qs.modules.common.widgets.events
import QtQuick
import QtQuick.Layouts

// Clock hover popup: date, uptime and the top of the Board.
// one task source (macOS: one Reminders store feeds every surface): the Dashboard Board's
// "To do" and "Doing" columns, top 3. Settings-card rows.
StyledPopup {
    id: root
    property string formattedDate: Qt.locale().toString(DateTime.clock.date, "dddd, d MMMM yyyy")
    function boardCards(k) {
        const out = [];
        if (!k) return out;
        for (let c = 0; c < Math.min(2, k.length); c++) {
            const items = k[c] ? k[c].items : [];
            for (let i = 0; i < items.length; i++) out.push({ text: items[i].text, doing: c === 1 });
        }
        return out;
    }
    readonly property var openCards: boardCards(Dashboard.kanban)
    readonly property var next: root.loaded ? CalendarEvents.upcoming(2, true) : [] // today and tomorrow
    onShownChanged: if (root.shown) Notes.refresh()
    Component.onCompleted: Dashboard.loadData() // the Board file is read on first use

    ColumnLayout {
        id: columnLayout
        anchors.centerIn: parent
        spacing: Appearance.spacing.s

        StyledPopupHeaderRow {
            icon: "calendar_month"
            label: root.formattedDate
        }

        StyledPopupValueRow {
            icon: "timelapse"
            label: Translation.tr("Up for")
            value: DateTime.formatDuration(DateTime.uptimeSeconds, false)
        }

        StyledPopupValueRow {
            visible: CalendarEvents.any || root.next.length > 0
            icon: "event"
            label: Translation.tr("Next")
            value: root.next.length === 0 ? Translation.tr("Nothing today or tomorrow") : root.next.length > 3 ? Translation.tr("+%1 more").arg(root.next.length - 3) : ""
        }
        Repeater {
            model: root.next.slice(0, 3)
            EventLine {
                required property var modelData
                entry: modelData
                Layout.fillWidth: true
                Layout.preferredWidth: 280
                Layout.leftMargin: 18
            }
        }

        StyledPopupValueRow {
            icon: "view_kanban"
            label: Translation.tr("Board")
            value: root.openCards.length === 0 ? Translation.tr("Nothing to do") : Translation.tr("%1 open").arg(root.openCards.length)
        }

        Repeater {
            model: root.openCards.slice(0, 3)
            delegate: RowLayout {
                required property var modelData
                Layout.fillWidth: true
                Layout.maximumWidth: 300
                Layout.leftMargin: 26
                spacing: Appearance.spacing.s
                Rectangle {
                    implicitWidth: 6; implicitHeight: 6; radius: 1
                    color: modelData.doing ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                }
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: modelData.text
                    color: Appearance.colors.colOnLayer1
                    font.pixelSize: Appearance.font.pixelSize.smallie
                }
            }
        }
        StyledText {
            visible: root.openCards.length > 3
            Layout.leftMargin: 26
            text: Translation.tr("+%1 more on the Board").arg(root.openCards.length - 3)
            color: Appearance.colors.colSubtext
            font.pixelSize: Appearance.font.pixelSize.smaller
        }
    }
}
