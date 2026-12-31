import QtQuick
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.settings.components

SettingsPage {
    id: page
    title: Translation.tr("Region & language")

    property string systemLang: ""
    property var locales: []
    property string message: ""

    Runner { id: runner }
    Component.onCompleted: {
        runner.run(["bash", "-c", "localectl status | sed -n 's/.*LANG=//p' | head -1; echo ---; localectl list-locales 2>/dev/null"], (c, out) => {
            const [cur, list] = out.split("---\n");
            page.systemLang = cur.trim();
            page.locales = (list ?? "").trim().split("\n").filter(Boolean);
        });
    }

    function localeName(code) {
        const l = Qt.locale(code.replace(/\..*$/, ""));
        return l.nativeLanguageName ? `${l.nativeLanguageName} (${l.nativeTerritoryName})` : code; // C and POSIX have no language
    }

    SettingsGroup {
        title: Translation.tr("Language")
        SettingsRow {
            title: Translation.tr("Shell language")
            subtitle: Translation.tr("Language of the top bar, the Dashboard and other shell parts.")
            SettingsComboBox { // languages by their own name (Qt.locale(code).nativeLanguageName), not codes like he_HE
                options: [{ label: Translation.tr("Same as the system"), value: "auto" }].concat((Translation.allAvailableLanguages ?? []).map(l => ({ label: page.localeName(l), value: l })))
                current: Config.options.language.ui
                onSelected: v => Config.options.language.ui = v
            }
        }
        SettingsRow {
            title: Translation.tr("System language")
            subtitle: page.locales.length > 1 ? Translation.tr("Used by apps after you log in again. Needs your password.") : Translation.tr("Only one language is installed on this system.")
            SettingsComboBox {
                enabled: page.locales.length > 1
                options: (page.locales.length ? page.locales : [page.systemLang]).map(l => ({ label: page.localeName(l), value: l }))
                current: page.systemLang
                onSelected: v => {
                    const was = page.systemLang;
                    page.systemLang = v;
                    runner.act(["localectl", "set-locale", `LANG=${v}`], code => {
                        page.message = code === 0 ? Translation.tr("Log out and back in to use the new language.") : Translation.tr("The language couldn't be changed.");
                        if (code !== 0 && page.systemLang === v) page.systemLang = was; // the menu shows what is really set
                    });
                }
            }
        }
        SettingsRow {
            visible: page.message.length > 0
            title: page.message
            minHeight: 44
        }
    }

    SettingsGroup {
        title: Translation.tr("Formats")
        CfgCombo {
            title: Translation.tr("Calendar")
            subtitle: Translation.tr("First day of the week and date names in the calendar.")
            path: "calendar.locale"
            comboWidth: Appearance.room(280)
            options: [{ label: Translation.tr("Automatic"), value: "auto" }].concat(["en-GB", "en-US", "de-DE", "fr-FR", "es-ES", "it-IT", "pt-BR", "nl-NL", "sv-SE", "pl-PL", "ru-RU", "ja-JP", "zh-CN", "ko-KR", "hi-IN", "ar-SA"]
                .map(c => ({ label: `${Qt.locale(c.replace("-", "_")).nativeLanguageName} (${Qt.locale(c.replace("-", "_")).nativeTerritoryName})`, value: c })))
        }
        SettingsRow { // also sets the with-year format (DateTime.date), which stayed dd/MM/yyyy after picking 12/31
            title: Translation.tr("Short date")
            SettingsSegmented {
                options: [{ label: "31/12", value: "dd/MM" }, { label: "12/31", value: "MM/dd" }]
                currentValue: Config.options.time.shortDateFormat
                onSelected: v => {
                    Config.options.time.shortDateFormat = v;
                    Config.options.time.dateWithYearFormat = v === "MM/dd" ? "MM/dd/yyyy" : "dd/MM/yyyy";
                }
            }
        }
        CfgCombo {
            title: Translation.tr("Date in the top bar")
            path: "time.dateFormat"
            comboWidth: 220
            options: [
                { label: Translation.tr("Wed, 31/12"), value: "ddd, dd/MM" }, { label: Translation.tr("Wed, 12/31"), value: "ddd, MM/dd" },
                { label: Translation.tr("Wed 31 Dec"), value: "ddd d MMM" }, { label: Translation.tr("Wed, Dec 31"), value: "ddd, MMM d" }
            ]
        }
    }
}
