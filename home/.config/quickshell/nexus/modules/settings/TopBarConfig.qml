import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.settings.components

SettingsPage {
    id: page
    title: Translation.tr("Top bar")
    readonly property bool ownBar: Setups.has("bar") // it reads the position, the hiding and the number of desktops

    SettingsGroup {
        title: Translation.tr("Layout")
        SettingsRow {
            title: Translation.tr("Position")
            subtitle: Setups.barPlaces.length < 4 ? Translation.tr("This setup has its own bar with its own place.") : ""
            SettingsSegmented {
                options: [{ label: Translation.tr("Top"), value: "top" }, { label: Translation.tr("Bottom"), value: "bottom" }, { label: Translation.tr("Left"), value: "left" }, { label: Translation.tr("Right"), value: "right" }]
                    .filter(o => Setups.barPlaces.includes(o.value))
                currentValue: Setups.barPlace
                onSelected: v => Setups.setBarPlace(v)
            }
        }
        CfgSwitch {
            title: Translation.tr("Automatically hide")
            subtitle: Translation.tr("The bar appears when the pointer reaches the screen edge.")
            path: "bar.autoHide.enable"
        }
        CfgSegmented {
            title: Translation.tr("Style")
            readonly property bool used: !page.ownBar || (Setups.data.folder ?? Setups.current) === "shapes"
            enabled: used
            subtitle: used ? "" : Translation.tr("The bar of this setup doesn't use this.")
            path: "bar.cornerStyle"
            options: [{ label: Translation.tr("Attached"), value: 0 }, { label: Translation.tr("Floating"), value: 1 }, { label: Translation.tr("Flat"), value: 2 }]
        }
        CfgSegmented {
            title: Translation.tr("Groups")
            enabled: !page.ownBar
            subtitle: page.ownBar ? Translation.tr("The bar of this setup doesn't use this.") : ""
            path: "bar.borderless"
            options: [{ label: Translation.tr("Boxed"), value: false }, { label: Translation.tr("Separated by lines"), value: true }]
        }
        CfgSwitch {
            title: Translation.tr("Show tooltips on click")
            subtitle: page.ownBar ? Translation.tr("The bar of this setup doesn't use this.") : Translation.tr("Instead of when hovering.")
            enabled: !page.ownBar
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
            enabled: !page.ownBar
            subtitle: page.ownBar ? Translation.tr("The bar of this setup doesn't use this.") : ""
            path: "bar.workspaces.alwaysShowNumbers"
        }
        CfgSwitch {
            title: Translation.tr("Show app icons")
            enabled: !page.ownBar
            subtitle: page.ownBar ? Translation.tr("The bar of this setup doesn't use this.") : ""
            path: "bar.workspaces.showAppIcons"
        }
        CfgSwitch {
            title: Translation.tr("Tint app icons")
            subtitle: Translation.tr("Match icons to the colour scheme.")
            enabled: !page.ownBar && Config.options.bar.workspaces.showAppIcons
            path: "bar.workspaces.monochromeIcons"
        }
        SettingsRow {
            title: Translation.tr("Number style")
            enabled: !page.ownBar
            subtitle: page.ownBar ? Translation.tr("The bar of this setup doesn't use this.") : ""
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
        description: page.ownBar ? Translation.tr("The bar of this setup doesn't use this.") : Translation.tr("Quick actions shown in the bar.")
        CfgSwitch { title: Translation.tr("Screenshot"); path: "bar.utilButtons.showScreenSnip"; enabled: !page.ownBar }
        CfgSwitch { title: Translation.tr("Screen recording"); path: "bar.utilButtons.showScreenRecord"; enabled: !page.ownBar }
        CfgSwitch { title: Translation.tr("Colour picker"); path: "bar.utilButtons.showColorPicker"; enabled: !page.ownBar }
        CfgSwitch { title: Translation.tr("On-screen keyboard"); path: "bar.utilButtons.showKeyboardToggle" }
        CfgSwitch { title: Translation.tr("Microphone mute"); path: "bar.utilButtons.showMicToggle"; enabled: !page.ownBar }
        CfgSwitch { title: Translation.tr("Light and dark style"); path: "bar.utilButtons.showDarkModeToggle"; enabled: !page.ownBar }
        CfgSwitch { title: Translation.tr("Power mode"); path: "bar.utilButtons.showPerformanceProfileToggle"; enabled: !page.ownBar }
    }

    SettingsGroup {
        title: Translation.tr("Dashboard pages")
        description: Translation.tr("The list at the left of the Dashboard. The Overview is always there.")
        PageSwitch { title: Translation.tr("Media"); page: "media" }
        PageSwitch { title: Translation.tr("Clipboard"); page: "clipboard" }
        PageSwitch { title: Translation.tr("System"); page: "system" }
        PageSwitch { title: Translation.tr("Wallpapers"); page: "wallpapers" }
        PageSwitch { title: Translation.tr("Pins"); page: "pins" }
        PageSwitch { title: Translation.tr("Board"); page: "kanban" }
        PageSwitch { title: Translation.tr("Weather"); page: "weather" }
    }

    SettingsGroup {
        title: Translation.tr("Status")
        CfgSwitch {
            title: Translation.tr("Unread notification count")
            enabled: !page.ownBar
            subtitle: page.ownBar ? Translation.tr("The bar of this setup doesn't use this.") : ""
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
