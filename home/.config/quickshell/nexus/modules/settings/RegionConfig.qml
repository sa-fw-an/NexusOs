import QtQuick
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.components

SettingsPage {
    id: page
    title: Translation.tr("Region & language")

    property var lc: ({})            // LANG and the LC_* of the system
    readonly property string systemLang: page.lc.LANG ?? ""
    readonly property string region: page.lc.LC_TIME || page.systemLang
    property var installed: []        // what programs can use: "en_IN.UTF-8"
    property var names: ({})          // "en_IN" -> ["English", "India"]: found by typing "hindi", whatever it calls itself
    property string message: ""
    readonly property var regional: ["LC_TIME", "LC_NUMERIC", "LC_MONETARY", "LC_PAPER", "LC_MEASUREMENT", "LC_ADDRESS", "LC_TELEPHONE", "LC_NAME"]

    Runner { id: runner }
    Component.onCompleted: page.refresh()
    function refresh() {
        runner.run(["bash", "-c", `localectl status | sed -n '/LANG=\\|LC_\\|LANGUAGE=/{s/^ *System Locale: *//; s/^ *//; p}'; echo ---; { locale -a; echo ---; cat /usr/share/i18n/SUPPORTED; } 2>/dev/null | awk '/^---$/{all=1; next} !all{have[$1]=1; next} $2=="UTF-8"{n=$1; sub(/\\.UTF-8/,"",n); at=index(n,"@"); u=at?substr(n,1,at-1)".utf8"substr(n,at):n".utf8"; if (have[n]&&$1==n||have[u]) print at?substr(n,1,at-1)".UTF-8"substr(n,at):n".UTF-8"}' | sort -u; echo ---
awk 'FNR==1{l=""} /^language /{l=$0} /^territory /{t=$0; sub(/^[^"]*"/,"",l); sub(/".*/,"",l); sub(/^[^"]*"/,"",t); sub(/".*/,"",t); n=FILENAME; sub(/.*\\//,"",n); print n"\\t"l"\\t"t; nextfile}' /usr/share/i18n/locales/*_* 2>/dev/null`], (c, out) => {
            const [status, list, names] = out.split("---\n");
            const now = {}, known = {};
            for (const line of status.trim().split("\n")) {
                const i = line.indexOf("=");
                if (i > 0) now[line.slice(0, i)] = line.slice(i + 1);
            }
            for (const line of (names ?? "").trim().split("\n")) {
                const [code, language, territory] = line.split("\t");
                if (territory) known[code] = [language, territory];
            }
            page.names = known;
            page.lc = now;
            // not from "localectl list-locales": it leaves out those that are UTF-8 without saying so, like en_IN
            page.installed = (list ?? "").trim().split("\n").filter(l => /^[a-z]{2,3}_/.test(l));
        });
    }

    function bare(code) { return code.replace(/\.[^@]*/, ""); } // "en_IN.UTF-8" -> "en_IN"
    function localeName(code) {
        const c = page.bare(code), plain = c.replace(/@.*$/, ""), l = Qt.locale(plain), known = page.names[c];
        // Qt answers with another language for one it does not know
        if (l.name === plain && l.nativeLanguageName) return `${l.nativeLanguageName} (${l.nativeTerritoryName})${c === plain ? "" : " " + c.slice(plain.length + 1)}`;
        return known ? `${known[0]} (${known[1]})` : code;
    }
    function options(codes) {
        return codes.map(code => {
            const known = page.names[page.bare(code)], label = page.localeName(code), english = known ? `${known[0]} (${known[1]})` : "";
            return { label: english || label, value: code, note: label === english ? "" : label, find: code };
        }).sort((a, b) => a.label.localeCompare(b.label));
    }
    // every change names all of them: what is left out would be forgotten
    function apply(changes) {
        const was = page.lc, want = Object.assign({}, was, changes);
        page.lc = want;
        runner.act(["localectl", "set-locale", ...Object.keys(want).filter(k => want[k]).map(k => `${k}=${want[k]}`)], code => {
            page.message = code === 0 ? Translation.tr("Log out and back in to use it in every app.") : Translation.tr("It couldn't be changed.");
            if (code !== 0 && page.lc === want) page.lc = was; // the page shows what is really set
        });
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
            subtitle: page.installed.length > 1 ? Translation.tr("Used by apps after you log in again. Needs your password.") : Translation.tr("Only one language is installed on this system.")
            clickable: page.installed.length > 1
            showChevron: clickable
            onClicked: languageDialog.open()
            Chosen { text: page.systemLang ? page.localeName(page.systemLang) : "" }
        }
        SettingsRow {
            visible: page.message.length > 0
            title: page.message
            minHeight: 44
        }
    }

    SettingsGroup {
        title: Translation.tr("Formats")
        SettingsRow {
            title: Translation.tr("Region")
            subtitle: Translation.tr("Dates, numbers, currency and paper size in apps. Needs your password.")
            visible: page.installed.length > 1
            clickable: true
            showChevron: true
            onClicked: regionDialog.open()
            Chosen { text: page.region ? page.localeName(page.region) : "" }
        }
        SettingsRow {
            title: Translation.tr("Calendar")
            subtitle: Translation.tr("First day of the week and date names in the calendar.")
            clickable: true
            showChevron: true
            onClicked: calendarDialog.open()
            Chosen { text: Config.options.calendar.locale === "auto" ? Translation.tr("Automatic") : page.localeName(Config.options.calendar.locale.replace("-", "_")) }
        }
        SettingsRow { // also sets the format with the year (DateTime.date)
            id: shortDate
            readonly property var years: ({ "dd/MM": "dd/MM/yyyy", "MM/dd": "MM/dd/yyyy", "dd.MM.": "dd.MM.yyyy", "dd-MM": "dd-MM-yyyy", "MM-dd": "yyyy-MM-dd", "d MMM": "d MMM yyyy", "MMM d": "MMM d, yyyy" })
            title: Translation.tr("Short date")
            SettingsComboBox {
                options: Object.keys(shortDate.years).map(f => ({ label: page.sample(shortDate.years[f]), value: f }))
                current: Config.options.time.shortDateFormat
                onSelected: v => {
                    Config.options.time.shortDateFormat = v;
                    Config.options.time.dateWithYearFormat = shortDate.years[v];
                }
            }
        }
        CfgCombo {
            title: Translation.tr("Date in the top bar")
            path: "time.dateFormat"
            options: ["ddd, dd/MM", "ddd, MM/dd", "ddd, dd.MM.", "ddd d MMM", "ddd, MMM d", "ddd d MMM yyyy", "dddd, d MMMM", "dddd, MMMM d", "d MMMM yyyy", "dd/MM/yyyy", "MM/dd/yyyy", "yyyy-MM-dd"]
                .map(f => ({ label: page.sample(f), value: f }))
        }
    }
    component Chosen: StyledText { // what is set, at the right of a row that opens a list
        width: Math.min(implicitWidth, 260)
        elide: Text.ElideRight
        font.pixelSize: Appearance.font.pixelSize.small
        color: Appearance.colors.colSubtext
    }
    function sample(format) { return Qt.locale().toString(DateTime.now, format); } // today, written that way

    ChoiceDialog {
        id: languageDialog
        title: Translation.tr("System language")
        hint: Translation.tr("Search languages and countries")
        options: page.options(page.installed)
        current: page.systemLang
        onPicked: v => page.apply({ LANG: v })
    }
    ChoiceDialog {
        id: regionDialog
        title: Translation.tr("Region")
        hint: languageDialog.hint
        options: languageDialog.options
        current: page.region
        onPicked: v => page.apply(page.regional.reduce((all, k) => Object.assign(all, { [k]: v }), {}))
    }
    ChoiceDialog {
        id: calendarDialog
        title: Translation.tr("Calendar")
        hint: languageDialog.hint
        // the calendar brings its own names of days and months: also for languages that are not installed
        options: [{ label: Translation.tr("Automatic"), value: "auto" }].concat(page.options(Object.keys(page.names).filter(c => !c.includes("@") && Qt.locale(c).name === c)).map(o => Object.assign(o, { value: o.value.replace("_", "-") })))
        current: Config.options.calendar.locale
        onPicked: v => Config.options.calendar.locale = v
    }
}
