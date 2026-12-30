pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.states
import qs.modules.common.widgets.surface
import qs.modules.settings.components

// Calendars: the user's calendars by link (iCal format) or file. services/CalendarEvents.qml does the work.
SettingsPage {
    id: page
    title: Translation.tr("Calendars")
    subtitle: Translation.tr("Events from Google Calendar, Outlook, iCloud and others in the Dashboard, the clock and the widgets. They are only shown, never changed.")

    readonly property int most: 20
    property string message: ""
    property bool adding: false
    property var edited: null // the calendar whose dialog is open

    Component.onCompleted: if (CalendarEvents.sources.some(s => !s.file)) CalendarEvents.askKeyring(true)

    function add(where: var): void {
        if (page.adding) return;
        page.adding = true;
        page.message = "";
        CalendarEvents.add("", where, CalendarEvents.freeTint(), error => {
            page.adding = false;
            page.message = CalendarEvents.errorText(error);
            if (!error && where.link) link.text = ""; // a file leaves a half typed link alone
        });
    }
    function stateOf(s: var): string {
        const error = CalendarEvents.errorText(CalendarEvents.errorOf(s)), saved = CalendarEvents.saved[s.id];
        if (error && !(saved?.fetched > 0)) return error;
        const n = saved?.events?.length ?? 0, at = new Date(saved?.fetched ?? 0);
        const when = !(saved?.fetched > 0) ? "" : at.toDateString() === new Date(CalendarEvents.minute).toDateString() ? CalendarEvents.clock(at.getTime()) : `${CalendarEvents.dayText(at)}, ${CalendarEvents.clock(at.getTime())}`;
        const count = saved?.more ? Translation.tr("Many events, the nearest %1 are shown").arg(n) : n === 0 ? Translation.tr("No events in the next months") : n === 1 ? Translation.tr("1 event") : Translation.tr("%1 events").arg(n);
        return [error, count, when ? Translation.tr("updated %1").arg(when) : ""].filter(t => t).join(error ? "\n" : " · ");
    }

    FilePicker {
        id: picker
        title: Translation.tr("Choose a calendar file")
        filters: ["Calendar:*.ics;*.ical;*.ifb;*.icalendar"]
        onAccepted: path => page.add({ file: path })
    }

    SettingsGroup {
        title: Translation.tr("Your calendars")
        headerSuffix: SettingsButton {
            visible: CalendarEvents.any
            label: CalendarEvents.busy ? Translation.tr("Updating…") : Translation.tr("Update now")
            enabled: !CalendarEvents.busy
            onClicked: CalendarEvents.refresh("")
        }
        SettingsRow {
            visible: CalendarEvents.sources.length === 0
            icon: "calendar_month"
            title: Translation.tr("No calendar added yet")
            subtitle: Translation.tr("Add one with its link or from a file.")
        }
        Repeater {
            model: ScriptModel { values: CalendarEvents.sources.map(s => s.id) } // ids: with new objects ScriptModel gives rows each other's calendar
            delegate: SettingsRow {
                id: row
                required property string modelData
                readonly property var calendar: CalendarEvents.sources.find(s => s.id === row.modelData) ?? { id: row.modelData, name: "", color: "" }
                readonly property bool on: row.calendar.enabled !== false
                readonly property bool failed: CalendarEvents.errorOf(row.calendar) !== ""
                icon: row.failed ? "error" : row.calendar.file ? "draft" : "calendar_month"
                iconColor: row.failed ? Appearance.colors.colError : row.on ? CalendarEvents.tint(row.calendar.color) : Appearance.colors.colSubtext
                title: row.calendar.name
                subtitle: page.stateOf(row.calendar)
                HeaderIconButton {
                    icon: "edit"
                    iconSize: 18
                    tooltip: Translation.tr("Change or remove")
                    onClicked: { page.edited = row.calendar; editor.open(); }
                }
                StyledSwitch {
                    checked: row.on
                    Accessible.name: row.calendar.name
                    onClicked: CalendarEvents.change(row.modelData, { enabled: !row.on })
                }
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("Add a calendar")
        SettingsRow {
            title: Translation.tr("By link")
            subtitle: Translation.tr("The link is like a password: whoever has it can read your calendar. It is kept in the keyring.")
            belowContent: [
                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.topMargin: Appearance.spacing.xs
                    Layout.bottomMargin: Appearance.spacing.xs
                    spacing: Appearance.spacing.s
                    Repeater {
                        model: [
                            Translation.tr("Open the settings of Google Calendar in your browser."),
                            Translation.tr("Choose your calendar on the left, then “Integrate calendar”."),
                            Translation.tr("Copy the “Secret address in iCal format” and put it in here.")
                        ]
                        RowLayout {
                            id: step
                            required property string modelData
                            required property int index
                            Layout.fillWidth: true
                            spacing: Appearance.spacing.m
                            Rectangle {
                                implicitWidth: 24
                                implicitHeight: 24
                                radius: Math.min(12, Appearance.rounding.full)
                                color: Appearance.colors.colSecondaryContainer
                                StyledText { anchors.centerIn: parent; text: step.index + 1; font.pixelSize: Appearance.font.pixelSize.smaller; font.weight: Font.DemiBold; color: Appearance.colors.colOnSecondaryContainer }
                            }
                            StyledText {
                                Layout.fillWidth: true
                                wrapMode: Text.Wrap
                                text: step.modelData
                                font.pixelSize: Appearance.font.pixelSize.smallie
                                color: Appearance.colors.colOnLayer1
                            }
                        }
                    }
                },
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Appearance.spacing.s
                    SettingsTextField {
                        id: link
                        Layout.fillWidth: true
                        password: true
                        enabled: !page.adding
                        placeholderText: "https://… .ics"
                        onAccepted: if (addLink.enabled) addLink.clicked()
                        onTextChanged: page.message = ""
                    }
                    SettingsButton {
                        id: addLink
                        label: page.adding ? Translation.tr("Checking…") : Translation.tr("Add")
                        suggested: true
                        enabled: !page.adding && link.text.trim() !== "" && CalendarEvents.sources.length < page.most
                        onClicked: page.add({ link: link.text })
                    }
                }
            ]
            SettingsButton {
                label: Translation.tr("Open Google Calendar")
                onClicked: Qt.openUrlExternally("https://calendar.google.com/calendar/r/settings")
            }
        }
        SettingsRow {
            visible: page.message !== ""
            icon: "error"
            iconColor: Appearance.colors.colError
            title: page.message
            wrapTitle: true
        }
        SettingsRow {
            title: Translation.tr("From a file")
            subtitle: Translation.tr("A calendar file (.ics) on this computer. Changes in the file are taken over.")
            SettingsButton {
                label: Translation.tr("Choose…")
                enabled: !page.adding && !picker.running && CalendarEvents.sources.length < page.most
                onClicked: picker.open()
            }
        }
        SettingsRow {
            title: Translation.tr("Other services")
            subtitle: Translation.tr("Outlook: Settings › Calendar › Shared calendars, publish it and copy the ICS link. iCloud: share it as a public calendar. Nextcloud and Proton: share it with a link.")
        }
    }

    SettingsGroup {
        title: Translation.tr("Notifications")
        CfgCombo {
            title: Translation.tr("Before an event")
            subtitle: Translation.tr("Not for events that take the whole day. Do not disturb keeps them quiet.")
            path: "calendar.remindBefore"
            options: [{ label: Translation.tr("Off"), value: 0 }].concat([5, 10, 30].map(m => ({ label: Translation.tr("%1 minutes before").arg(m), value: m })))
        }
    }

    SettingsDialog {
        id: editor
        property string error: ""
        property bool checking: false
        property bool removing: false
        property string color: ""
        property int visit: 0
        onClosed: editor.visit++
        readonly property bool byLink: !page.edited?.file
        title: editor.removing ? Translation.tr("Remove this calendar?") : Translation.tr("Calendar")
        description: editor.removing ? Translation.tr("Its events and its link are deleted here. The calendar itself stays as it is.") : ""
        onAboutToShow: {
            editor.error = "";
            editor.removing = editor.checking = false;
            editor.color = page.edited?.color ?? "accent";
            nameField.text = page.edited?.name ?? "";
            newLink.text = "";
        }
        function save(): void {
            if (editor.checking || nameField.text.trim() === "") return;
            const id = page.edited.id, look = { name: nameField.text.trim(), color: editor.color };
            if (newLink.text.trim() === "") { CalendarEvents.change(id, look); editor.close(); return; }
            editor.checking = true;
            editor.error = "";
            const visit = editor.visit;
            CalendarEvents.relink(id, newLink.text, error => {
                if (visit !== editor.visit) return; // closed meanwhile, maybe open for another calendar
                editor.checking = false;
                editor.error = CalendarEvents.errorText(error);
                if (error) return;
                CalendarEvents.change(id, look);
                editor.close();
            });
        }
        SettingsTextField {
            id: nameField
            Layout.fillWidth: true
            visible: !editor.removing
            maximumLength: 80
            placeholderText: Translation.tr("Name")
            onAccepted: editor.save()
        }
        RowLayout {
            Layout.fillWidth: true
            visible: !editor.removing
            spacing: Appearance.spacing.s
            Repeater {
                model: CalendarEvents.tints
                Rectangle {
                    id: swatch
                    required property var modelData
                    readonly property bool chosen: editor.color === swatch.modelData.id
                    implicitWidth: 32
                    implicitHeight: 32
                    radius: Math.min(16, Appearance.rounding.full)
                    color: CalendarEvents.tint(swatch.modelData.id)
                    activeFocusOnTab: true
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: swatch.modelData.name
                    Accessible.checked: swatch.chosen
                    Accessible.onPressAction: editor.color = swatch.modelData.id
                    Keys.onSpacePressed: editor.color = swatch.modelData.id
                    Keys.onReturnPressed: editor.color = swatch.modelData.id
                    Keys.onEnterPressed: editor.color = swatch.modelData.id
                    MaterialSymbol { anchors.centerIn: parent; visible: swatch.chosen; text: "check"; iconSize: 18; color: Appearance.m3colors.m3background }
                    FocusRing { show: swatch.activeFocus }
                    MouseArea { id: swatchMouse; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor; onClicked: editor.color = swatch.modelData.id }
                    PopupToolTip { extraVisibleCondition: swatchMouse.containsMouse; text: swatch.modelData.name }
                }
            }
        }
        SettingsTextField {
            id: newLink
            Layout.fillWidth: true
            visible: editor.byLink && !editor.removing
            enabled: !editor.checking
            password: true
            placeholderText: Translation.tr("New link (only if it has changed)")
            onAccepted: editor.save()
        }
        StyledText {
            Layout.fillWidth: true
            visible: editor.error !== "" && !editor.removing
            wrapMode: Text.Wrap
            text: editor.error
            color: Appearance.colors.colError
            font.pixelSize: Appearance.font.pixelSize.smallie
        }
        buttons: [
            SettingsButton {
                visible: !editor.removing
                label: Translation.tr("Remove")
                destructive: true
                enabled: !editor.checking
                onClicked: editor.removing = true
            },
            Item { Layout.fillWidth: true },
            SettingsButton {
                label: Translation.tr("Cancel")
                onClicked: { if (editor.removing) editor.removing = false; else editor.close(); }
            },
            SettingsButton {
                visible: !editor.removing
                label: editor.checking ? Translation.tr("Checking…") : Translation.tr("Save")
                suggested: true
                enabled: !editor.checking && nameField.text.trim() !== ""
                onClicked: editor.save()
            },
            SettingsButton {
                visible: editor.removing
                label: Translation.tr("Remove")
                destructive: true
                onClicked: { CalendarEvents.remove(page.edited.id); editor.close(); }
            }
        ]
    }
}
