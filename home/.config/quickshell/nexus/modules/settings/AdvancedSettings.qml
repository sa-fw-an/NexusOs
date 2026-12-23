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
            subtitle: Translation.tr("The assistant in the left sidebar and other AI helpers.")
            path: "policies.ai"
            options: [{ label: Translation.tr("Off"), value: 0 }, { label: Translation.tr("On"), value: 1 }, { label: Translation.tr("Local only"), value: 2 }]
        }
        CfgText {
            visible: Config.options.policies.ai !== 0
            title: Translation.tr("Assistant instructions")
            subtitle: Translation.tr("The system prompt. {DISTRO}, {DE}, {DATETIME} and {WINDOWCLASS} are filled in.")
            path: "ai.systemPrompt"
            wide: true
        }
        CfgSwitch {
            visible: Config.options.policies.ai !== 0
            title: Translation.tr("Desktop clock style from the wallpaper")
            subtitle: Translation.tr("Uses Gemini to pick a style that suits the wallpaper. Needs a Gemini API key.")
            path: "background.widgets.clock.cookie.aiStyling"
        }
        SettingsRow {
            visible: Config.options.policies.ai !== 0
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
                    label: translationProc.running ? Translation.tr("Generating…") : Translation.tr("Generate")
                    enabled: !translationProc.running || translationProc.locale !== localeInput.text.trim()
                    onClicked: {
                        translationProc.locale = localeInput.text.trim();
                        translationProc.running = false;
                        translationProc.running = true;
                    }
                }
            }
        }
    }

    Process {
        id: translationProc
        property string locale: ""
        command: [Directories.aiTranslationScriptPath, translationProc.locale]
    }

    SettingsGroup {
        title: Translation.tr("Content")
        SettingsSwitchRow { // the only thing this policy still changes (WallpaperSelectorContent)
            title: Translation.tr("“Homework” folder in the wallpaper picker")
            subtitle: Translation.tr("Lists Pictures/homework next to your other folders.")
            checked: Config.options.policies.weeb === 1
            onToggled: v => Config.options.policies.weeb = v ? 1 : 0
        }
    }

    SettingsGroup {
        title: Translation.tr("Cheat sheet")
        description: Translation.tr("The shortcut overview (Super+/).")
        SettingsRow {
            title: Translation.tr("Super key symbol")
            belowContent: Flow {
                Layout.fillWidth: true
                spacing: Appearance.spacing.xs
                Repeater {
                    model: ["󰖳", "", "󰨡", "", "󰌽", "󰣇", "", "", "", "", "", "󱄛", "", "", "", "⌘", "󰀲", "󰟍", ""]
                    delegate: Rectangle {
                        id: glyph
                        required property string modelData
                        readonly property bool active: Config.options.cheatsheet.superKey === modelData
                        width: 40
                        height: 36
                        radius: Appearance.rounding.verysmall
                        color: active ? Appearance.colors.colSecondaryContainer : gm.containsMouse ? Appearance.colors.colLayer1Hover : Appearance.colors.colLayer1
                        border.width: active ? 0 : 1
                        border.color: Qt.alpha(Appearance.colors.colOutlineVariant, 0.8)
                        StyledText {
                            anchors.centerIn: parent
                            text: glyph.modelData
                            font.family: Appearance.font.family.iconNerd
                            font.pixelSize: 18
                            color: glyph.active ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                        }
                        MouseArea {
                            id: gm
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Config.options.cheatsheet.superKey = glyph.modelData
                        }
                    }
                }
            }
        }
        CfgSwitch { title: Translation.tr("Mac-style modifier symbols"); subtitle: Translation.tr("For example ⌃ for Ctrl and ⇧ for Shift."); path: "cheatsheet.useMacSymbol" }
        CfgSwitch { title: Translation.tr("Symbols for function keys"); path: "cheatsheet.useFnSymbol" }
        CfgSwitch { title: Translation.tr("Symbols for mouse buttons"); path: "cheatsheet.useMouseSymbol" }
        CfgSwitch { title: Translation.tr("Separate key caps"); subtitle: Translation.tr("Shows Ctrl + A instead of Ctrl A."); path: "cheatsheet.splitButtons" }
        CfgSlider { title: Translation.tr("Key text size"); path: "cheatsheet.fontSize.key"; from: 8; to: 30; stepSize: 1; unit: " px" }
        CfgSlider { title: Translation.tr("Description text size"); path: "cheatsheet.fontSize.comment"; from: 8; to: 30; stepSize: 1; unit: " px" }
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
            path: "resources.updateInterval"; from: 100; to: 10000; stepSize: 100; unit: " ms"
        }
        CfgText {
            title: Translation.tr("Web user agent")
            subtitle: Translation.tr("Sent to online services that need one.")
            path: "networking.userAgent"
            wide: true
        }
    }
}
