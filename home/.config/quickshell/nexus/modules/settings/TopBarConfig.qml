import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.components

SettingsPage {
    id: page
    title: Translation.tr("Top bar")

    readonly property int position: (Config.options.bar.bottom ? 1 : 0) | (Config.options.bar.vertical ? 2 : 0)

    SettingsGroup {
        title: Translation.tr("Layout")
        SettingsRow {
            title: Translation.tr("Position")
            SettingsSegmented {
                options: [{ label: Translation.tr("Top"), value: 0 }, { label: Translation.tr("Bottom"), value: 1 }, { label: Translation.tr("Left"), value: 2 }, { label: Translation.tr("Right"), value: 3 }]
                currentValue: page.position
                onSelected: v => {
                    Config.options.bar.bottom = (v & 1) !== 0;
                    Config.options.bar.vertical = (v & 2) !== 0;
                }
            }
        }
        CfgSwitch {
            title: Translation.tr("Automatically hide")
            subtitle: Translation.tr("The bar appears when the pointer reaches the screen edge.")
            path: "bar.autoHide.enable"
        }
        CfgSegmented {
            title: Translation.tr("Style")
            path: "bar.cornerStyle"
            options: [{ label: Translation.tr("Attached"), value: 0 }, { label: Translation.tr("Floating"), value: 1 }, { label: Translation.tr("Flat"), value: 2 }]
        }
        CfgSegmented {
            title: Translation.tr("Groups")
            path: "bar.borderless"
            options: [{ label: Translation.tr("Boxed"), value: false }, { label: Translation.tr("Separated by lines"), value: true }]
        }
        CfgSwitch {
            title: Translation.tr("Show tooltips on click")
            subtitle: Translation.tr("Instead of when hovering.")
            path: "bar.tooltips.clickToShow"
        }
    }

    SettingsGroup {
        title: Translation.tr("Desktops")
        CfgSlider {
            title: Translation.tr("Desktops shown")
            path: "bar.workspaces.shown"
            from: 1; to: 20; stepSize: 1; defaultValue: 10
        }
        CfgSwitch {
            title: Translation.tr("Always show numbers")
            path: "bar.workspaces.alwaysShowNumbers"
        }
        CfgSlider {
            visible: !Config.options.bar.workspaces.alwaysShowNumbers
            title: Translation.tr("Show numbers after holding Super for")
            path: "bar.workspaces.showNumberDelay"
            from: 0; to: 1000; stepSize: 50
            unit: " ms"
        }
        CfgSwitch {
            title: Translation.tr("Show app icons")
            path: "bar.workspaces.showAppIcons"
        }
        CfgSwitch {
            title: Translation.tr("Tint app icons")
            subtitle: Translation.tr("Match icons to the colour scheme.")
            enabled: Config.options.bar.workspaces.showAppIcons
            path: "bar.workspaces.monochromeIcons"
        }
        SettingsRow {
            title: Translation.tr("Number style")
            SettingsSegmented {
                readonly property var han: ["一", "二", "三", "四", "五", "六", "七", "八", "九", "十", "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十"]
                readonly property var roman: ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII", "XIII", "XIV", "XV", "XVI", "XVII", "XVIII", "XIX", "XX"]
                options: [{ label: "1 2 3", value: "[]" }, { label: Translation.tr("I II III"), value: JSON.stringify(roman) }, { label: Translation.tr("一 二 三"), value: JSON.stringify(han) }]
                currentValue: {
                    const v = JSON.stringify(Config.options.bar.workspaces.numberMap);
                    return options.some(o => o.value === v) ? v : "[]";
                }
                onSelected: v => Config.options.bar.workspaces.numberMap = JSON.parse(v)
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("Buttons")
        description: Translation.tr("Quick actions shown in the bar.")
        CfgSwitch { title: Translation.tr("Screenshot"); path: "bar.utilButtons.showScreenSnip" }
        CfgSwitch { title: Translation.tr("Screen recording"); path: "bar.utilButtons.showScreenRecord" }
        CfgSwitch { title: Translation.tr("Colour picker"); path: "bar.utilButtons.showColorPicker" }
        CfgSwitch { title: Translation.tr("On-screen keyboard"); path: "bar.utilButtons.showKeyboardToggle" }
        CfgSwitch { title: Translation.tr("Microphone mute"); path: "bar.utilButtons.showMicToggle" }
        CfgSwitch { title: Translation.tr("Light and dark style"); path: "bar.utilButtons.showDarkModeToggle" }
        CfgSwitch { title: Translation.tr("Power mode"); path: "bar.utilButtons.showPerformanceProfileToggle" }
    }

    SettingsGroup {
        title: Translation.tr("Status")
        CfgSwitch {
            title: Translation.tr("Unread notification count")
            path: "bar.indicators.notifications.showUnreadCount"
        }
        CfgSwitch {
            title: Translation.tr("Weather")
            subtitle: Translation.tr("Location and units are in Desktop › Weather.")
            path: "bar.weather.enable"
        }
    }

    SettingsGroup {
        title: Translation.tr("System tray")
        CfgSwitch {
            title: Translation.tr("Show new icons")
            subtitle: Translation.tr("Otherwise new tray icons start hidden in the overflow menu.")
            path: "tray.invertPinnedItems"
        }
        CfgSwitch {
            title: Translation.tr("Tint tray icons")
            path: "tray.monochromeIcons"
        }
    }
}
