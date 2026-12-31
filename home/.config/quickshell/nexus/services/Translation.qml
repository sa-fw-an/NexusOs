pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

Singleton {
    id: root

    property var translations: ({})
    property var generatedTranslations: ({})
    property var availableLanguages: ["en_US"]
    property var availableGeneratedLanguages: []
    property var allAvailableLanguages: {
        const combined = new Set([...root.availableLanguages, ...root.availableGeneratedLanguages]);
        return Array.from(combined).sort();
    }
    property bool isLoading: false
    property string translationKeepSuffix: "/*keep*/"
    property string translationsDir: Quickshell.shellPath("translations")
    property string generatedTranslationsDir: Directories.shellConfig + "/translations"

    property string languageCode: {
        var configLang = Config?.options.language.ui ?? "auto";

        if (configLang !== "auto")
            return configLang;

        return Qt.locale().name;
    }
    // omarchy Commons/I18n.qml `rightToLeft`: true for right-to-left languages (he, ar, fa, ur…).
    // Windows bind LayoutMirroring to it (Bar, Dashboard, notification popup, Settings).
    readonly property bool rightToLeft: Qt.locale(root.languageCode.replace(/\..*$/, "")).textDirection === Qt.RightToLeft

    TranslationScanner {
        id: scanLanguagesProcess
        translationsDir: root.translationsDir
        onLanguagesScanned: (languages) => {
            root.availableLanguages = [...languages];
        }
    }

    TranslationScanner {
        id: scanGeneratedLanguagesProcess
        translationsDir: root.generatedTranslationsDir
        onLanguagesScanned: (languages) => {
            root.availableGeneratedLanguages = [...languages];
        }
    }

    // the file for a language: its own, else one of the same language ("es_ES" and "es_AR" read es_MX). Not for Chinese,
    // which has two scripts, and not for English, the language of the texts themselves.
    function nearest(code: string, there: var): string {
        const lang = code.replace(/[_.@-].*$/, "");
        return there.includes(code) || lang === "zh" || lang === "en" ? code : there.find(l => l === lang || l.startsWith(lang + "_")) ?? code;
    }
    readonly property string ownFile: root.nearest(root.languageCode, root.availableGeneratedLanguages)
    // a file of the user for exactly this language comes before a shipped one for its neighbour
    readonly property string shippedFile: root.availableGeneratedLanguages.includes(root.languageCode) ? root.languageCode : root.nearest(root.languageCode, root.availableLanguages)
    onShippedFileChanged: { translationFileView.languageCode = root.shippedFile; translationFileView.reread(); }
    onOwnFileChanged: { generatedTranslationFileView.languageCode = root.ownFile; generatedTranslationFileView.reread(); }

    TranslationReader {
        id: translationFileView
        translationsDir: root.translationsDir
        languageCode: root.shippedFile
        onContentLoaded: (data) => {
            root.translations = data;
            root.isLoading = false;
        }
    }

    TranslationReader {
        id: generatedTranslationFileView
        translationsDir: root.generatedTranslationsDir
        languageCode: root.ownFile
        onContentLoaded: (data) => {
            root.generatedTranslations = data;
            root.isLoading = false;
        }
    }

    function tr(text) {
        // Special cases
        if (!text) return "";
        var key = text.toString();
        if (root.isLoading || (!root?.translations?.hasOwnProperty(key) && !root?.generatedTranslations?.hasOwnProperty(key)))
            return key;
        
        // Normal cases
        var translation = root.translations[key] || root.generatedTranslations[key] || key;
        if (typeof translation !== "string") return key; // a translated file can hold anything
        if (translation.endsWith(root.translationKeepSuffix)) {
            translation = translation.substring(0, translation.length - root.translationKeepSuffix.length).trim();
        }
        return translation;
    }

    component TranslationScanner: Process {
        id: translationScanner
        required property string translationsDir
        signal languagesScanned(var languages)

        command: ["find", translationScanner.translationsDir, "-name", "*.json", "-exec", "basename", "{}", ".json", ";"]
        running: true

        stdout: StdioCollector {
            id: languagesCollector
            onStreamFinished: {
                const output = languagesCollector.text;
                const files = output.split('\n').map(f => f.trim()).filter(f => f); // the folder may be empty
                translationScanner.languagesScanned(files);
            }
        }

        onExited: (exitCode, exitStatus) => {
            if (exitCode !== 0) {
                translationScanner.languagesScanned(["en_US"]);
            }
        }
    }

    component TranslationReader: FileView {
        id: translationReader
        required property string translationsDir
        property string languageCode: root.languageCode
        signal contentLoaded(var data)

        function reread() { // Proper reload in case the file was incorrect before
            translationReader.path = "";
            translationReader.path = `${translationReader.translationsDir}/${translationReader.languageCode}.json`;
            translationReader.reload();
        }
        path: ""

        onLoaded: {
            var textContent = "";
            try {
                textContent = text();
                var jsonData = JSON.parse(textContent);
                translationReader.contentLoaded(jsonData);
            } catch (e) {
                console.log("[Translation] Failed to load translations:", e);
                translationReader.contentLoaded({});
            }
        }
        onLoadFailed: error => {
            translationReader.contentLoaded({});
        }
    }
}
