pragma ComponentBehavior: Bound
import qs.services
import QtQuick
import QtQuick.Dialogs
import Quickshell
import Quickshell.Io
import qs.modules.common.widgets
import qs.modules.settings.components

SettingsPage {
    id: page
    title: Translation.tr("Search")

    readonly property string home: Quickshell.env("HOME")
    readonly property var defaults: ({ apps: true, files: true, calculator: true, system: true, web: true, folders: ["~"],
                                      webSearchUrl: "https://www.google.com/search?q=" })
    property var prefs: page.defaults

    FileView {
        id: prefsFile
        path: `${page.home}/.config/nexusos/spotlight.json`
        printErrors: false // no file = defaults (Settings → Search writes it on the first change)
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
                title: modelData === "~" ? Translation.tr("Home") : modelData.split("/").pop()
                subtitle: modelData === "~" ? "" : modelData.replace(page.home, "~")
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
            const path = decodeURIComponent(String(selectedFolder).replace(/^file:\/\//, "")).replace(page.home, "~");
            if (!(page.prefs.folders ?? []).includes(path)) page.setPref("folders", (page.prefs.folders ?? []).concat([path]));
        }
    }

    SettingsGroup {
        title: Translation.tr("Desktop grid search")
        description: Translation.tr("The search field above the desktop grid.")
        CfgSwitch {
            title: Translation.tr("Typo-tolerant matching")
            subtitle: Translation.tr("Finds results despite typos, but may miss acronyms.")
            path: "search.sloppy"
        }
        CfgText { title: Translation.tr("Web search address"); path: "search.engineBaseUrl"; wide: true; placeholder: "https://www.google.com/search?q=" }
    }

    SettingsGroup {
        title: Translation.tr("Desktop grid prefixes")
        description: Translation.tr("Type one of these first to search only that kind of result.")
        CfgText { title: Translation.tr("Actions"); path: "search.prefix.action"; fieldWidth: 80 }
        CfgText { title: Translation.tr("Clipboard"); path: "search.prefix.clipboard"; fieldWidth: 80 }
        CfgText { title: Translation.tr("Emoji"); path: "search.prefix.emojis"; fieldWidth: 80 }
        CfgText { title: Translation.tr("Math"); path: "search.prefix.math"; fieldWidth: 80 }
        CfgText { title: Translation.tr("Shell command"); path: "search.prefix.shellCommand"; fieldWidth: 80 }
        CfgText { title: Translation.tr("Web search"); path: "search.prefix.webSearch"; fieldWidth: 80 }
    }
}
