pragma ComponentBehavior: Bound
import qs.services
import qs.services.dashboard
import qs.services.dashboard.notes
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.surface
import qs.modules.common.widgets.events
import qs.modules.ii.bar.dashboard
import qs.modules.ii.bar.dashboard.rows
import QtQuick
import Quickshell
import QtQuick.Layouts

// Dashboard > Board: reminders (macOS Reminders): write it, choose when. The same list as Spotlight's "remind".
DashCard {
    id: root
    title: CalendarEvents.any ? Translation.tr("Reminders and events") : Translation.tr("Reminders")
    pad: 12
    titleX: 16
    Component.onCompleted: Notes.refresh()
    onVisibleChanged: if (visible) look.restart()
    Connections { // one set in Spotlight meanwhile
        target: Dashboard
        function onOpenChanged() { if (Dashboard.open) look.restart(); }
    }
    // not in the panel's first frames: this starts Python, which took the processor from them
    Timer { id: look; interval: 400; onTriggered: if (Dashboard.open) Notes.refresh() }
    readonly property var times: {
        field.text; Dashboard.open; DateTime.hours; // worked out again when it is about to be used, and when the evening or the day is over
        const now = new Date(), eve = new Date(now), morn = new Date(now);
        eve.setHours(19, 0, 0, 0);
        morn.setDate(morn.getDate() + 1); morn.setHours(9, 0, 0, 0);
        return [{ label: Translation.tr("10 min"), ms: 600000 }, { label: Translation.tr("1 hour"), ms: 3600000 }]
            .concat(now.getHours() < 18 ? [{ label: Translation.tr("Evening"), at: eve.getTime() }] : [])
            .concat([{ label: Translation.tr("Tomorrow"), at: morn.getTime() }]);
    }
    readonly property var events: root.visible ? CalendarEvents.upcoming(7, false) : [] // this week's, among the reminders
    readonly property var entries: Notes.reminders.map(r => ({ at: r.at * 1000, reminder: r })).concat(root.events.map(e => ({ at: e.start, event: e }))).sort((a, b) => a.at - b.at)
    readonly property var rows: { // the second of two equal ones gets a number
        const seen = {};
        return root.entries.map(e => { const k = JSON.stringify(e), n = seen[k] = (seen[k] ?? 0) + 1; return n > 1 ? JSON.stringify(Object.assign({ n: n }, e)) : k; });
    }
    function add(t) {
        const what = field.text.trim();
        if (what === "") return;
        Notes.remind(t.at ?? Date.now() + t.ms, what);
        field.text = "";
    }
    ColumnLayout {
        anchors.fill: parent
        spacing: Appearance.spacing.s
        SearchField {
            id: field
            Layout.fillWidth: true
            icon: "add_alert"
            placeholderText: Translation.tr("Remind me to…")
            onAccepted: root.add(root.times[1])
            Component.onCompleted: text = Dashboard.drafts.reminder ?? ""
            onTextChanged: Dashboard.drafts.reminder = text
        }
        RowLayout { // Enter takes the filled one
            Layout.fillWidth: true
            visible: field.text.trim() !== ""
            spacing: Appearance.spacing.xs
            Repeater {
                model: root.times
                SettingsButton {
                    id: chip
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    Layout.preferredWidth: chip.implicitWidth - 12
                    label: chip.modelData.label
                    suggested: chip.index === 1
                    onClicked: root.add(chip.modelData)
                }
            }
        }
        EmptyHint {
            Layout.fillWidth: true
            Layout.leftMargin: Appearance.spacing.xs
            visible: root.entries.length === 0 && !Notes.cancelled && field.text.trim() === ""
            text: Translation.tr("Nothing planned. Write what, then choose when.")
        }
        StyledListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            // rows by what they say: with a list of new objects it jumped to its top after every change
            model: ScriptModel { values: root.rows }
            delegate: Loader {
                id: entry
                required property string modelData
                readonly property var it: JSON.parse(entry.modelData)
                width: ListView.view.width
                sourceComponent: entry.it.event ? eventRow : reminderRow
                Component {
                    id: eventRow
                    EventLine { entry: entry.it.event }
                }
                Component {
                    id: reminderRow
                    TabRow {
                        opens: false
                        title: entry.it.reminder.text
                        titleElide: Text.ElideRight
                        detail: DateTime.untilText(entry.it.reminder.at * 1000)
                        icon: "alarm"
                        actionIcon: "close"
                        actionTip: Translation.tr("Cancel reminder")
                        onActed: Notes.cancel(entry.it.reminder)
                    }
                }
            }
        }
        RowLayout { // a cancelled one can be brought back for a few seconds; below the list, so that no row moves under the pointer
            Layout.fillWidth: true
            visible: Notes.cancelled !== null
            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: Translation.tr("Cancelled “%1”").arg(Notes.cancelled?.text ?? "")
                color: Appearance.colors.colOnSurfaceVariant
                font.pixelSize: Appearance.font.pixelSize.smallie
            }
            SettingsButton { label: Translation.tr("Undo"); onClicked: Notes.undoCancel() }
        }
    }
}
