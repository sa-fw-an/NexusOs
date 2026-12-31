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

    SettingsGroup {
        title: Translation.tr("Hidden apps")
        description: Translation.tr("Not on the app screen. Spotlight still finds them when you type the whole name.")
        headerSuffix: SettingsButton {
            label: Translation.tr("Hide an app…")
            onClicked: hideDialog.open()
        }
        SettingsRow {
            visible: page.hiddenApps.length === 0
            title: Translation.tr("No hidden apps")
        }
        Repeater {
            model: page.hiddenApps
            delegate: SettingsRow {
                id: hiddenRow
                required property var modelData
                title: modelData.name
                SettingsButton {
                    label: Translation.tr("Show")
                    onClicked: Config.options.search.hiddenApps = Array.from(Config.options.search.hiddenApps).filter(id => id !== hiddenRow.modelData.id)
                }
            }
        }
    }
    readonly property var hiddenApps: {
        DesktopEntries.applications.values.length; // the lookup alone does not tell a binding when the list is there
        return Array.from(Config.options.search.hiddenApps).map(id => ({ id: id, name: DesktopEntries.byId(id)?.name || id })).sort((a, b) => a.name.localeCompare(b.name));
    }

    // last: the answer comes some seconds after the page, and what is below it would move under the pointer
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

    AppDialog {
        id: addDialog
        title: Translation.tr("Add a startup app")
        isAdded: id => page.hs.startup.some(a => a.cmd === page.hs.launchCommand(id)) // can't be added twice
        onChosen: (id, name) => page.hs.setStartup(page.hs.startup.concat([{ name: name, cmd: page.hs.launchCommand(id), enabled: true }]))
    }
    AppDialog {
        id: hideDialog
        title: Translation.tr("Hide an app")
        action: Translation.tr("Hide")
        isAdded: id => page.hiddenApps.some(a => a.id.toLowerCase() === id.toLowerCase())
        addedText: Translation.tr("Hidden")
        onChosen: id => Config.options.search.hiddenApps = Array.from(Config.options.search.hiddenApps).concat([id])
    }
}
