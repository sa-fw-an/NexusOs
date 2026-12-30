pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.request
import qs.modules.settings.components
import qs.modules.common.themeicons

SettingsPage {
    id: page
    title: Translation.tr("Apps")

    readonly property var hs: HyprSettings
    readonly property string helper: Quickshell.shellPath("scripts/settings/default-apps.py")
    property var defaults: ({})
    property bool loaded: false

    property bool failed: false
    Component.onCompleted: listProc.ask()
    // both lists start many programs: read again only while something that was asked for here is not there yet
    property string wanted: ""
    onLookedAgain: if (page.setting === 0 && page.offers[page.wanted]?.installed === false) listProc.ask()
    property int setting: 0 // choices on their way: the list would still say what was before
    Request {
        id: listProc
        command: [page.helper, "list"]
        onAnswered: text => {
            try {
                page.defaults = JSON.parse(text);
                page.loaded = true;
            } catch (e) {}
            page.failed = !page.loaded;
            offersProc.ask();
        }
    }
    function setDefault(cat, id) {
        const show = v => {
            const d = Object.assign({}, page.defaults);
            d[cat] = Object.assign({}, d[cat], { current: v });
            page.defaults = d;
        };
        const was = page.defaults[cat]?.current ?? "";
        show(id);
        listProc.cancel();
        page.setting++;
        runner.act([page.helper, "set", cat, id], code => {
            page.setting--;
            if (page.setting === 0 && page.offers[page.wanted]?.installed === false) listProc.ask(); // the choice stopped it
            page.message = code === 0 ? "" : Translation.tr("The default app couldn't be changed.");
            if (code !== 0 && page.defaults[cat]?.current === id) show(was); // the menu shows what is really set
        });
    }
    property string message: ""
    Runner { id: runner }

    readonly property var defaultCats: [
        { cat: "web", label: Translation.tr("Web") }, { cat: "mail", label: Translation.tr("Mail") }, { cat: "calendar", label: Translation.tr("Calendar") },
        { cat: "music", label: Translation.tr("Music") }, { cat: "video", label: Translation.tr("Video") }, { cat: "photos", label: Translation.tr("Photos") },
        { cat: "documents", label: Translation.tr("Documents (Word)"), offer: "office" }, { cat: "sheets", label: Translation.tr("Tables (Excel)"), offer: "office" },
        { cat: "slides", label: Translation.tr("Presentations (PowerPoint)"), offer: "office" }, { cat: "books", label: Translation.tr("E-books"), offer: "books" },
        { cat: "pdf", label: Translation.tr("Documents (PDF)") }, { cat: "files", label: Translation.tr("Files") }, { cat: "text", label: Translation.tr("Text editor") },
        { cat: "terminal", label: Translation.tr("Terminal") }
    ]

    // free programs for what is missing (nexus-open): one line each, one button; the button only opens the question
    property var offers: ({})
    readonly property string opener: Quickshell.env("HOME") + "/.local/bin/nexus-open"
    Request {
        id: offersProc
        command: [page.opener, "offers"]
        onAnswered: text => { try { page.offers = JSON.parse(text); } catch (e) {} }
    }
    readonly property var offerRows: [
        { id: "office", icon: "description", title: Translation.tr("Word, Excel and PowerPoint files") }, { id: "books", icon: "menu_book", title: Translation.tr("E-books") },
        { id: "mail", icon: "mail", title: Translation.tr("Mail and calendar on this computer") },
        { id: "camera", icon: "photo_camera", title: Translation.tr("Take pictures with the camera") }, { id: "calculator", icon: "calculate", title: Translation.tr("Calculator") },
        { id: "scan", icon: "scanner", title: Translation.tr("Scan paper") },
        { id: "disks", icon: "hard_drive", title: Translation.tr("Format USB sticks and see disks") }, { id: "phones", icon: "smartphone", title: Translation.tr("Photos from an iPhone or camera by cable") },
        { id: "shares", icon: "folder_shared", title: Translation.tr("Shared folders of Windows computers") }
    ].filter(r => page.offers[r.id]?.installed === false)

    SettingsGroup {
        title: Translation.tr("Default apps")
        loading: !page.loaded && !page.failed
        description: Translation.tr("Apps used to open links and files.")
        SettingsRow {
            visible: !page.loaded
            title: page.failed ? Translation.tr("The list of apps could not be read") : Translation.tr("Looking for apps…")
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
            visible: page.message.length > 0
            icon: "error"
            iconColor: Appearance.colors.colError
            title: page.message
        }
        SettingsRow {
            readonly property var missing: page.loaded ? page.defaultCats.filter(c => !c.offer && ((page.defaults[c.cat] ?? { apps: [] }).apps ?? []).length === 0).map(c => c.label) : []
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
        visible: page.offerRows.length > 0
        title: Translation.tr("Not installed yet")
        description: Translation.tr("Free programs for things this computer cannot do now. They are only installed when you say so.")
        Repeater {
            model: page.offerRows
            delegate: SettingsRow {
                id: offRow
                required property var modelData
                readonly property var info: page.offers[offRow.modelData.id] ?? ({})
                icon: offRow.modelData.icon
                title: offRow.modelData.title
                subtitle: offRow.info.disk ? Translation.tr("%1: downloads %2, takes %3 on the disk").arg(offRow.info.name).arg(offRow.info.download).arg(offRow.info.disk) : offRow.info.name ?? ""
                SettingsButton {
                    label: Translation.tr("Install…")
                    onClicked: {
                        page.wanted = offRow.modelData.id;
                        Quickshell.execDetached([page.opener, "offer", page.wanted]);
                    }
                }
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
            onTextChanged: addDialog.picked = "" // another search: the app picked before may not be in the list any more
            onAccepted: {
                if (!addDialog.picked && appSearch.text.trim()) addDialog.picked = addDialog.apps.find(a => !addDialog.isAdded(a.id))?.id ?? "";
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
                activeFocusOnTab: true
                keyNavigationEnabled: true
                Keys.onPressed: event => {
                    if (event.key !== Qt.Key_Space && event.key !== Qt.Key_Return && event.key !== Qt.Key_Enter) return;
                    currentItem?.press();
                    event.accepted = true;
                }
                model: addDialog.apps
                delegate: Rectangle {
                    id: appItem
                    function press() { am.press(); }
                    required property var modelData
                    readonly property bool added: addDialog.isAdded(modelData.id)
                    readonly property bool selected: addDialog.picked === modelData.id
                    width: ListView.view.width
                    height: 40
                    radius: Appearance.rounding.verysmall - 2
                    color: selected ? Appearance.colors.colCurrent : am.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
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
                            source: ThemeIcons.path(appItem.modelData.icon, "application-x-executable")
                        }
                        StyledText {
                            Layout.fillWidth: true
                            text: appItem.modelData.name
                            elide: Text.ElideRight
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.weight: appItem.selected ? Font.Medium : Font.Normal
                            color: appItem.added ? Appearance.colors.colSubtext : appItem.selected ? Appearance.colors.colOnCurrent : Appearance.colors.colOnLayer1
                        }
                        StyledText {
                            visible: appItem.added
                            text: Translation.tr("Added")
                            font.pixelSize: Appearance.font.pixelSize.smallie
                            color: Appearance.colors.colSubtext
                        }
                    }
                    KeyMouseArea {
                        id: am
                        stop: false
                        label: appItem.modelData.name
                        ring: appItem.ListView.isCurrentItem && appItem.ListView.view.activeFocus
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
