pragma ComponentBehavior: Bound
import qs.services
import QtQuick
import QtQuick.Dialogs
import Quickshell
import Quickshell.Io
import qs.modules.settings.components
import qs.modules.common.store
import "components/cfg.js" as Cfg

SettingsPage {
    id: page
    title: Translation.tr("Search")

    readonly property string home: Quickshell.env("HOME")
    readonly property var defaults: ({ apps: true, files: true, calculator: true, system: true, web: true, folders: ["~"],
                                      webSearchUrl: "https://www.google.com/search?q=" })
    property var prefs: page.defaults

    SafeFile {
        id: prefsFile
        path: `${page.home}/.config/nexusos/spotlight.json`
        label: "search settings" // no file = defaults (written on the first change)
        watch: true
        onLoaded: {
            try {
                page.prefs = Object.assign({}, page.defaults, JSON.parse(text()));
            } catch (e) {}
        }
    }
    function setPref(key, value) {
        const p = Object.assign({}, page.prefs);
        p[key] = value;
        page.prefs = p;
        prefsFile.setText(JSON.stringify(p, null, 2));
    }

    readonly property var engines: [
        { label: Translation.tr("Google"), value: "https://www.google.com/search?q=" },
        { label: Translation.tr("DuckDuckGo"), value: "https://duckduckgo.com/?q=" },
        { label: Translation.tr("Bing"), value: "https://www.bing.com/search?q=" },
        { label: Translation.tr("Brave Search"), value: "https://search.brave.com/search?q=" },
        { label: Translation.tr("Startpage"), value: "https://www.startpage.com/search?q=" }
    ]

    SettingsGroup {
        title: Translation.tr("Spotlight")
        description: Translation.tr("Results shown when you press Super+Space.")
        Repeater {
            model: [
                { key: "apps", label: Translation.tr("Apps") },
                { key: "files", label: Translation.tr("Files and folders") },
                { key: "calculator", label: Translation.tr("Calculator and conversions") },
                { key: "system", label: Translation.tr("System actions"), sub: Translation.tr("Lock, sleep, restart, shut down and log out.") },
                { key: "web", label: Translation.tr("Web search") }
            ]
            delegate: SettingsSwitchRow {
                required property var modelData
                title: modelData.label
                subtitle: modelData.sub ?? ""
                checked: page.prefs[modelData.key] !== false
                onToggled: v => page.setPref(modelData.key, v)
            }
        }
        SettingsRow {
            visible: page.prefs.web !== false
            title: Translation.tr("Search engine")
            SettingsComboBox {
                implicitWidth: 200
                options: {
                    const o = page.engines.slice();
                    if (!o.some(e => e.value === page.prefs.webSearchUrl)) o.push({ label: Translation.tr("Custom"), value: page.prefs.webSearchUrl });
                    return o;
                }
                current: page.prefs.webSearchUrl
                onSelected: v => page.setPref("webSearchUrl", v)
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("Search locations")
        description: Translation.tr("Folders Spotlight looks in for files.")
        visible: page.prefs.files !== false
        headerSuffix: SettingsButton {
            label: Translation.tr("Add folder…")
            onClicked: folderDialog.open()
        }
        Repeater {
            model: page.prefs.folders ?? []
            delegate: SettingsRow {
                id: fRow
                required property string modelData
                required property int index
                title: modelData === "~" ? Translation.tr("Home") : modelData.split("/").pop() || modelData
                subtitle: modelData === "~" ? "" : Cfg.tilde(modelData, page.home)
                SettingsButton {
                    label: Translation.tr("Remove")
                    enabled: (page.prefs.folders ?? []).length > 1
                    onClicked: {
                        const l = page.prefs.folders.slice();
                        l.splice(fRow.index, 1);
                        page.setPref("folders", l);
                    }
                }
            }
        }
    }

    FolderDialog {
        id: folderDialog
        title: Translation.tr("Add a search location")
        onAccepted: {
            const path = Cfg.tilde(decodeURIComponent(String(selectedFolder).replace(/^file:\/\//, "")), page.home);
            if (!(page.prefs.folders ?? []).includes(path)) page.setPref("folders", (page.prefs.folders ?? []).concat([path]));
        }
    }

}
