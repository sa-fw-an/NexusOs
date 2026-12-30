import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.settings.components

SettingsPage {
    id: page
    title: Translation.tr("Advanced")

    readonly property string configPath: FileUtils.trimFileProtocol(`${Directories.config}/nexusos/config.json`)
    property bool copied: false

    SettingsGroup {
        title: Translation.tr("Configuration file")
        description: Translation.tr("Every shell option, including a few not shown in Settings, is stored here.")
        SettingsRow {
            title: Translation.tr("config.json")
            subtitle: page.configPath.replace(Quickshell.env("HOME"), "~")
            SettingsButton {
                label: page.copied ? Translation.tr("Copied") : Translation.tr("Copy path")
                onClicked: {
                    Quickshell.clipboardText = page.configPath;
                    page.copied = true;
                    copiedTimer.restart();
                }
                Timer {
                    id: copiedTimer
                    interval: 1500
                    onTriggered: page.copied = false
                }
            }
            SettingsButton {
                label: Translation.tr("Open")
                onClicked: Qt.openUrlExternally(`file://${page.configPath}`)
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("AI")
        CfgSegmented {
            title: Translation.tr("AI features")
            subtitle: Translation.tr("The chat in the left sidebar, and helpers that use Gemini. An AI agent you set up yourself is separate.")
            path: "policies.ai"
            options: [{ label: Translation.tr("Off"), value: 0 }, { label: Translation.tr("On"), value: 1 }, { label: Translation.tr("Local only"), value: 2 }]
        }
        CfgSwitch { // always there: the sidebar stays on when the chat is switched off
            title: Translation.tr("Left sidebar")
            subtitle: Translation.tr("Holds the chat and an AI agent of your own. Enter API keys in the chat with /key.")
                + (Config.options.sidebar.left.replacesDashboard ? " " + Translation.tr("While it is on, Super+A opens it instead of the Dashboard.") : "")
            path: "sidebar.left.enable"
        }
        CfgText {
            visible: Config.options.policies.ai !== 0
            title: Translation.tr("Assistant instructions")
            subtitle: Translation.tr("The system prompt. {DISTRO}, {DE}, {DATETIME} and {WINDOWCLASS} are filled in.")
            path: "ai.systemPrompt"
            wide: true
        }
        CfgSwitch {
            visible: Config.options.policies.ai === 1 // sends the picture to Google
            title: Translation.tr("Desktop clock style from the wallpaper")
            subtitle: Translation.tr("Uses Gemini to pick a style that suits the wallpaper. Needs a Gemini API key.")
            path: "background.widgets.clock.cookie.aiStyling"
        }
        SettingsRow {
            visible: Config.options.policies.ai === 1
            title: Translation.tr("Translate the shell")
            subtitle: Translation.tr("Generates a translation with Gemini. Takes about 2 minutes and needs a Gemini API key.")
            belowContent: RowLayout {
                Layout.fillWidth: true
                spacing: Appearance.spacing.s
                SettingsTextField {
                    id: localeInput
                    Layout.fillWidth: true
                    placeholderText: Translation.tr("Locale code, for example fr_FR")
                    text: Config.options.language.ui === "auto" ? Qt.locale().name : Config.options.language.ui
                }
                SettingsButton {
                    label: translating.locale ? Translation.tr("Generating…") : Translation.tr("Generate")
                    enabled: localeInput.text.trim().length > 0 && translating.locale !== localeInput.text.trim()
                    onClicked: {
                        const locale = localeInput.text.trim();
                        translating.locale = locale;
                        // it takes minutes and tells itself how it went, also when the page is left
                        translating.act(["bash", "-c", '"$@"; true', "x", Directories.aiTranslationScriptPath, locale], () => { if (translating.locale === locale) translating.locale = ""; });
                    }
                }
            }
        }
    }

    Runner {
        id: translating
        property string locale: ""
    }

    SettingsGroup {
        title: Translation.tr("Services")
        CfgSlider {
            title: Translation.tr("Song recognition gives up after")
            path: "musicRecognition.timeout"; from: 10; to: 100; stepSize: 2; unit: " s"
        }
        CfgSlider {
            title: Translation.tr("Song recognition listens every")
            path: "musicRecognition.interval"; from: 2; to: 10; stepSize: 1; unit: " s"
        }
        CfgSlider {
            title: Translation.tr("Update system resources every")
            path: "resources.updateInterval"; factor: 0.001; from: 0.1; to: 10; stepSize: 0.1
            formatValue: v => `${Math.round(v * 10) / 10} s`
        }
        CfgText {
            title: Translation.tr("Web user agent")
            subtitle: Translation.tr("Sent to online services that need one.")
            path: "networking.userAgent"
            wide: true
        }
    }
}
