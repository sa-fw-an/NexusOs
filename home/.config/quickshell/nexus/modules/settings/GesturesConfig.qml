import QtQuick
import qs.services
import qs.modules.settings.components

SettingsPage {
    id: page
    title: Translation.tr("Gestures")
    Component.onCompleted: HyprSettings.refreshLive() // a mouse or keyboard plugged in since

    readonly property var hs: HyprSettings
    readonly property var g: hs.gestures

    function same(a, b) {
        return JSON.stringify((a ?? []).slice().sort()) === JSON.stringify((b ?? []).slice().sort());
    }

    SettingsGroup {
        title: Translation.tr("Swipe gestures")
        description: Translation.tr("Multi-finger swipes on the touchpad.")
        visible: page.hs.hasTouchpad
        SettingsRow {
            title: Translation.tr("Switch desktops")
            subtitle: Translation.tr("Swipe left or right to move between desktops.")
            SettingsSegmented {
                options: [
                    { label: Translation.tr("Off"), value: [] },
                    { label: Translation.tr("3 fingers"), value: [3] },
                    { label: Translation.tr("4 fingers"), value: [4] },
                    { label: Translation.tr("Both"), value: [3, 4] }
                ]
                currentValue: page.g.swipe
                onSelected: v => page.hs.setGestures({ swipe: v, mission: page.g.mission })
            }
        }
        SettingsRow {
            title: Translation.tr("Mission Control")
            subtitle: Translation.tr("Swipe up to see all windows and desktops, down to go back.")
            SettingsSegmented {
                options: [
                    { label: Translation.tr("Off"), value: [] },
                    { label: Translation.tr("3 fingers"), value: [3] },
                    { label: Translation.tr("4 fingers"), value: [4] }
                ]
                currentValue: page.g.mission
                onSelected: v => page.hs.setGestures({ swipe: page.g.swipe, mission: v })
            }
        }
        SettingsSwitchRow {
            title: Translation.tr("Reverse desktop swipe direction")
            subtitle: Translation.tr("Desktops follow the direction your fingers move.")
            checked: page.hs.value("gestures.workspace_swipe_invert", true)
            onToggled: v => page.hs.set("gestures.workspace_swipe_invert", v)
        }
        SettingsSliderRow {
            title: Translation.tr("Swipe distance")
            subtitle: Translation.tr("How far to swipe to complete a desktop switch.")
            from: 300; to: 1200; stepSize: 50; defaultValue: 700
            fromLabel: Translation.tr("Short"); toLabel: Translation.tr("Long")
            formatValue: v => `${Math.round(v)} px`
            value: page.hs.value("gestures.workspace_swipe_distance", 700)
            onMoved: v => page.hs.set("gestures.workspace_swipe_distance", Math.round(v))
        }
    }

    SettingsGroup {
        visible: !page.hs.hasTouchpad
        SettingsRow {
            title: Translation.tr("No touchpad found")
            subtitle: Translation.tr("Gestures need a touchpad.")
        }
    }

    SettingsGroup {
        title: Translation.tr("Keyboard alternatives")
        SettingsRow {
            title: Translation.tr("Mission Control")
            Keycaps { keys: ["Super", "Tab"] }
        }
        SettingsRow {
            title: Translation.tr("Switch windows")
            Keycaps { keys: ["Alt", "Tab"] }
        }
        SettingsRow {
            title: Translation.tr("Previous or next desktop")
            Keycaps { keys: ["Ctrl", "Super", "←/→"] }
        }
    }
}
