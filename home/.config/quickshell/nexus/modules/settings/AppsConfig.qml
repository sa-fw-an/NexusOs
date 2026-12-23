pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.components

SettingsPage {
    id: page
    title: Translation.tr("Apps")

    readonly property var hs: HyprSettings
    readonly property string helper: Quickshell.shellPath("scripts/settings/default-apps.py")
    property var defaults: ({})
    property bool loaded: false

    Process {
        id: listProc
        running: true
        command: [page.helper, "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    page.defaults = JSON.parse(text);
                    page.loaded = true;
                } catch (e) {}
            }
        }
    }
    function setDefault(cat, id) {
        const d = Object.assign({}, page.defaults);
        d[cat] = Object.assign({}, d[cat], { current: id });
        page.defaults = d;
        Quickshell.execDetached([page.helper, "set", cat, id]);
    }

    readonly property var defaultCats: [
        { cat: "web", label: Translation.tr("Web") }, { cat: "mail", label: Translation.tr("Mail") }, { cat: "calendar", label: Translation.tr("Calendar") },
        { cat: "music", label: Translation.tr("Music") }, { cat: "video", label: Translation.tr("Video") }, { cat: "photos", label: Translation.tr("Photos") },
        { cat: "pdf", label: Translation.tr("Documents (PDF)") }, { cat: "files", label: Translation.tr("Files") }, { cat: "text", label: Translation.tr("Text editor") },
        { cat: "terminal", label: Translation.tr("Terminal") }
    ]

    SettingsGroup {
        title: Translation.tr("Default apps")
        description: Translation.tr("Apps used to open links and files.")
        SettingsRow {
            visible: !page.loaded
            title: Translation.tr("Looking for apps…")
        }
        Repeater {
            model: page.loaded ? page.defaultCats : []
            delegate: SettingsRow {
                id: defRow
                required property var modelData
                readonly property var info: page.defaults[modelData.cat] ?? { current: "", apps: [] }
                // a category with no app is not a dead-end row; it is listed once in the info row below
                visible: defRow.info.apps.length > 0
                title: modelData.label
                SettingsComboBox {
                    implicitWidth: 260
                    visible: defRow.info.apps.length > 0
                    options: {
                        const opts = defRow.info.apps.map(a => ({ label: a.name, value: a.id }));
                        if (defRow.info.current && !opts.some(o => o.value === defRow.info.current))
                            opts.unshift({ label: DesktopEntries.byId(defRow.info.current.replace(/\.desktop$/, ""))?.name ?? defRow.info.current.replace(/\.desktop$/, ""), value: defRow.info.current }); // name, not the raw id
                        return opts;
                    }
                    current: defRow.info.current
                    onSelected: v => page.setDefault(defRow.modelData.cat, v)
                }
            }
        }
        SettingsRow {
            readonly property var missing: page.loaded ? page.defaultCats.filter(c => ((page.defaults[c.cat] ?? { apps: [] }).apps ?? []).length === 0).map(c => c.label) : []
            visible: missing.length > 0
            icon: "info"
            iconColor: Appearance.colors.colSubtext
            title: Translation.tr("No app installed for %1").arg(missing.join(", "))
            subtitle: Translation.tr("Install one and it shows up here.")
            // not a dead end (GNOME Settings > Default Apps links out the same way): the Arch wiki's list of
            // applications by category, in the default browser
            SettingsButton {
                label: Translation.tr("Find apps")
                onClicked: Qt.openUrlExternally("https://wiki.archlinux.org/title/List_of_applications")
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("Startup apps")
        description: Translation.tr("Apps that open when you log in.")
        headerSuffix: SettingsButton {
            label: Translation.tr("Add app…")
            onClicked: addDialog.open()
        }
        SettingsRow {
            visible: page.hs.startup.length === 0
            title: Translation.tr("No startup apps")
        }
        Repeater {
            model: page.hs.startup
            delegate: SettingsRow {
                id: stRow
                required property var modelData
                required property int index
                title: modelData.name
                subtitle: modelData.cmd
                SettingsButton {
                    label: Translation.tr("Remove")
                    onClicked: {
                        const l = page.hs.startup.slice();
                        l.splice(stRow.index, 1);
                        page.hs.setStartup(l);
                    }
                }
                StyledSwitch {
                    checked: stRow.modelData.enabled
                    onClicked: {
                        const l = page.hs.startup.map(a => Object.assign({}, a));
                        l[stRow.index].enabled = checked;
                        page.hs.setStartup(l);
                    }
                }
            }
        }
        SettingsRow {
            title: Translation.tr("Started by NexusOS")
            subtitle: Translation.tr("Spotlight, Mission Control, the desktop shell and system services always start.")
            dimmed: false // says how it is; nothing to switch
        }
    }

    SettingsDialog {
        id: addDialog
        title: Translation.tr("Add a startup app")
        width: 480
        property string picked: ""
        onOpened: {
            appSearch.text = "";
            addDialog.picked = "";
            appSearch.forceActiveFocus();
        }
        readonly property var apps: {
            const q = appSearch.text.trim().toLowerCase();
            return DesktopEntries.applications.values.filter(a => !a.noDisplay && (!q || a.name.toLowerCase().includes(q)))
                .sort((a, b) => a.name.localeCompare(b.name)).slice(0, 200);
        }
        // apps already in the list can't be added twice; Enter adds the picked (or first) match
        function isAdded(id) {
            return page.hs.startup.some(a => a.cmd === page.hs.launchCommand(id));
        }
        SettingsTextField {
            id: appSearch
            Layout.fillWidth: true
            placeholderText: Translation.tr("Search apps")
            wrapMode: TextEdit.NoWrap
            onAccepted: {
                if (!addDialog.picked) addDialog.picked = addDialog.apps.find(a => !addDialog.isAdded(a.id))?.id ?? "";
                if (addDialog.picked) addBtn.clicked();
            }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 280
            radius: Appearance.rounding.verysmall
            color: Appearance.m3colors.m3surfaceContainer
            clip: true
            StyledText {
                anchors.centerIn: parent
                visible: addDialog.apps.length === 0
                text: Translation.tr("No apps match “%1”").arg(appSearch.text.trim())
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
            ListView {
                anchors.fill: parent
                anchors.margins: Appearance.spacing.xs
                boundsBehavior: Flickable.StopAtBounds
                model: addDialog.apps
                delegate: Rectangle {
                    id: appItem
                    required property var modelData
                    readonly property bool added: addDialog.isAdded(modelData.id)
                    readonly property bool selected: addDialog.picked === modelData.id
                    width: ListView.view.width
                    height: 40
                    radius: Appearance.rounding.verysmall - 2
                    color: selected ? Appearance.colors.colSecondaryContainer : am.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Appearance.spacing.s
                        anchors.rightMargin: Appearance.spacing.s
                        spacing: Appearance.spacing.s
                        Image {
                            Layout.preferredWidth: 22
                            Layout.preferredHeight: 22
                            sourceSize.width: 22
                            sourceSize.height: 22
                            source: Quickshell.iconPath(appItem.modelData.icon, "application-x-executable")
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: appItem.modelData.name
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: appItem.added ? Appearance.colors.colSubtext : appItem.selected ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                        }
                        StyledText {
                            visible: appItem.added
                            text: Translation.tr("Added")
                            font.pixelSize: Appearance.font.pixelSize.smallie
                            color: Appearance.colors.colSubtext
                        }
                    }
                    MouseArea {
                        id: am
                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: !appItem.added
                        cursorShape: Qt.PointingHandCursor
                        onClicked: addDialog.picked = appItem.modelData.id
                        onDoubleClicked: addBtn.clicked()
                    }
                }
            }
        }
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Cancel"); onClicked: addDialog.close() },
            SettingsButton {
                id: addBtn
                label: Translation.tr("Add")
                suggested: true
                enabled: addDialog.picked.length > 0
                onClicked: {
                    const e = DesktopEntries.byId(addDialog.picked);
                    page.hs.setStartup(page.hs.startup.concat([{ name: e?.name ?? addDialog.picked, cmd: page.hs.launchCommand(addDialog.picked), enabled: true }]));
                    addDialog.close();
                }
            }
        ]
    }
}
