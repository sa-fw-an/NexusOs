import qs.modules.common.motion
import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.components

SettingsPage {
    id: page
    title: Translation.tr("Mouse & touchpad")
    Component.onCompleted: HyprSettings.refreshLive() // a mouse or keyboard plugged in since

    readonly property var hs: HyprSettings

    // Touchpad speed/acceleration live on the touchpad device, so changing them never moves the mouse's values
    // (and vice versa). The first time either is changed, pin the other side's current value.
    function pinTouchpad() {
        const t = hs.state.touchpad ?? {};
        if (t.sensitivity === undefined) hs.setTouchpad("sensitivity", hs.value("input.sensitivity", 0));
        if (t.accel_profile === undefined) hs.setTouchpad("accel_profile", hs.value("input.accel_profile", "") || "adaptive");
    }

    SettingsGroup {
        title: Translation.tr("General")
        SettingsRow {
            title: Translation.tr("Primary button")
            subtitle: Translation.tr("Order of the left and right buttons on mice and touchpads.")
            SettingsSegmented {
                options: [{ label: Translation.tr("Left"), value: false }, { label: Translation.tr("Right"), value: true }]
                currentValue: page.hs.value("input.left_handed", false)
                onSelected: v => page.hs.set("input.left_handed", v)
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("Touchpad")
        visible: page.hs.hasTouchpad
        SettingsSliderRow {
            title: Translation.tr("Touchpad speed")
            from: -1; to: 1; defaultValue: 0
            formatValue: v => `${Math.round((v + 1) * 100)}%` // % like Scroll speed (default 100%), not raw -1..1
            fromLabel: Translation.tr("Slow"); toLabel: Translation.tr("Fast")
            value: page.hs.touchpadValue("sensitivity", 0)
            onMoved: v => page.hs.setTouchpad("sensitivity", Math.round(v * 100) / 100)
        }
        SettingsSwitchRow {
            title: Translation.tr("Pointer acceleration")
            subtitle: Translation.tr("Moving faster moves the pointer further.")
            checked: (page.hs.touchpadValue("accel_profile", "") || "adaptive") !== "flat"
            onToggled: v => page.hs.setTouchpad("accel_profile", v ? "adaptive" : "flat")
        }
        SettingsSwitchRow {
            title: Translation.tr("Natural scrolling")
            subtitle: Translation.tr("Scrolling moves the content, not the view.")
            checked: page.hs.value("input.touchpad.natural_scroll", true)
            onToggled: v => {
                page.hs.set("input.touchpad.natural_scroll", v);
                page.hs.setTouchpad("natural_scroll", v);
            }
        }
        SettingsSliderRow {
            title: Translation.tr("Scroll speed")
            from: 0.1; to: 1.5; defaultValue: 0.5 // custom/general.lua
            fromLabel: Translation.tr("Slower"); toLabel: Translation.tr("Faster")
            formatValue: v => `${Math.round(v * 100)}%`
            value: page.hs.value("input.touchpad.scroll_factor", 1)
            onMoved: v => page.hs.set("input.touchpad.scroll_factor", Math.round(v * 100) / 100)
        }
        SettingsRow {
            title: Translation.tr("Scroll method")
            SettingsSegmented {
                options: [{ label: Translation.tr("Two fingers"), value: "2fg" }, { label: Translation.tr("Edge"), value: "edge" }]
                currentValue: page.hs.value("input.scroll_method", "") || "2fg"
                onSelected: v => page.hs.set("input.scroll_method", v)
            }
        }
        SettingsSwitchRow {
            title: Translation.tr("Tap to click")
            subtitle: Translation.tr("Tap the touchpad to click.")
            checked: page.hs.value("input.touchpad.tap_to_click", true)
            onToggled: v => page.hs.set("input.touchpad.tap_to_click", v)
        }
        SettingsSwitchRow {
            title: Translation.tr("Tap and drag")
            subtitle: Translation.tr("Double-tap and hold to drag.")
            enabled: page.hs.value("input.touchpad.tap_to_click", true)
            checked: page.hs.value("input.touchpad.tap_and_drag", true)
            onToggled: v => page.hs.set("input.touchpad.tap_and_drag", v)
        }
        SettingsRow {
            title: Translation.tr("Secondary click")
            subtitle: page.hs.value("input.touchpad.clickfinger_behavior", false)
                ? Translation.tr("Click with two fingers for a right click, three for a middle click.")
                : Translation.tr("Click the bottom-right corner for a right click.")
            SettingsSegmented {
                options: [{ label: Translation.tr("Two fingers"), value: true }, { label: Translation.tr("Corner"), value: false }]
                currentValue: page.hs.value("input.touchpad.clickfinger_behavior", false)
                onSelected: v => page.hs.set("input.touchpad.clickfinger_behavior", v)
            }
        }
        SettingsSwitchRow {
            title: Translation.tr("Disable while typing")
            subtitle: Translation.tr("Ignore the touchpad while you type.")
            checked: page.hs.value("input.touchpad.disable_while_typing", true)
            onToggled: v => page.hs.set("input.touchpad.disable_while_typing", v)
        }
        CfgSwitch {
            title: Translation.tr("Off while a mouse is connected")
            subtitle: Translation.tr("It comes back when you unplug the mouse or its receiver, or with the touchpad key.")
            path: "touchpad.offWithMouse"
        }
        SettingsSwitchRow {
            title: Translation.tr("Middle click emulation")
            subtitle: Translation.tr("Press the left and right buttons together for a middle click.")
            checked: page.hs.value("input.touchpad.middle_button_emulation", false)
            onToggled: v => page.hs.set("input.touchpad.middle_button_emulation", v)
        }
    }

    SettingsGroup {
        title: Translation.tr("Mouse")
        description: page.hs.hasMouse ? "" : Translation.tr("No mouse connected. These settings apply when one is plugged in.")
        SettingsSliderRow {
            title: Translation.tr("Mouse speed")
            from: -1; to: 1; defaultValue: 0
            formatValue: v => `${Math.round((v + 1) * 100)}%` // % like Scroll speed (default 100%), not raw -1..1
            fromLabel: Translation.tr("Slow"); toLabel: Translation.tr("Fast")
            value: page.hs.value("input.sensitivity", 0)
            onMoved: v => {
                page.pinTouchpad();
                page.hs.set("input.sensitivity", Math.round(v * 100) / 100);
            }
        }
        SettingsSwitchRow {
            title: Translation.tr("Mouse acceleration")
            subtitle: Translation.tr("Moving faster moves the pointer further.")
            checked: (page.hs.value("input.accel_profile", "") || "adaptive") !== "flat"
            onToggled: v => {
                page.pinTouchpad();
                page.hs.set("input.accel_profile", v ? "adaptive" : "flat");
            }
        }
        SettingsSwitchRow {
            title: Translation.tr("Natural scrolling")
            subtitle: Translation.tr("Scrolling moves the content, not the view.")
            checked: page.hs.value("input.natural_scroll", false)
            onToggled: v => page.hs.set("input.natural_scroll", v)
        }
        SettingsSliderRow {
            title: Translation.tr("Scroll speed")
            from: 0.1; to: 1.5; defaultValue: 1
            fromLabel: Translation.tr("Slower"); toLabel: Translation.tr("Faster")
            formatValue: v => `${Math.round(v * 100)}%`
            value: page.hs.value("input.scroll_factor", 1)
            onMoved: v => page.hs.set("input.scroll_factor", Math.round(v * 100) / 100)
        }
    }

    SettingsGroup {
        title: Translation.tr("Touchscreen")
        visible: page.hs.hasTouchscreen
        SettingsSwitchRow {
            title: Translation.tr("Touchscreen")
            subtitle: Translation.tr("Use the screen as an input device.")
            checked: page.hs.value("input.touchdevice.enabled", true)
            onToggled: v => page.hs.set("input.touchdevice.enabled", v)
        }
    }

    SettingsGroup {
        title: Translation.tr("Try it")
        description: Translation.tr("Scroll the list and double-click the square to check your settings.")
        SettingsRow {
            minHeight: 180
            belowContent: RowLayout {
                Layout.fillWidth: true
                spacing: Appearance.spacing.l
                Rectangle {
                    Layout.fillWidth: true
                    implicitWidth: 380
                    implicitHeight: 148
                    radius: Appearance.rounding.verysmall
                    color: Appearance.colors.colLayer1
                    clip: true
                    ListView {
                        id: testList
                        anchors.fill: parent
                        anchors.margins: Appearance.spacing.s
                        model: 60
                        spacing: 0
                        boundsBehavior: Flickable.StopAtBounds
                        delegate: StyledText {
                            required property int index
                            width: ListView.view.width
                            height: 26
                            leftPadding: Appearance.spacing.s
                            text: Translation.tr("Line %1").arg(index + 1)
                            font.pixelSize: Appearance.font.pixelSize.smallie
                            color: index % 10 === 0 ? Appearance.colors.colOnLayer1 : Appearance.colors.colSubtext
                        }
                    }
                }
                Rectangle {
                    id: clickTarget
                    property int clicks: 0
                    property bool doubled: false
                    implicitWidth: 148
                    implicitHeight: 148
                    radius: Appearance.rounding.verysmall
                    color: doubled ? Appearance.colors.colSecondaryContainer : Appearance.colors.colLayer1
                    Behavior on color {
                        CAnim { baseDuration: Appearance.animation.motion.defaultEffects }
                    }
                    StyledText {
                        anchors.centerIn: parent
                        width: parent.width - 16
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        text: clickTarget.doubled ? Translation.tr("Double-click detected") : clickTarget.clicks > 0 ? Translation.tr("Single click") : Translation.tr("Double-click here")
                        font.pixelSize: Appearance.font.pixelSize.smallie
                        color: clickTarget.doubled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colSubtext
                    }
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onClicked: { clickTarget.clicks++; clickTarget.doubled = false; }
                        onDoubleClicked: { clickTarget.doubled = true; resetTimer.restart(); }
                    }
                    Timer {
                        id: resetTimer
                        interval: 1500
                        onTriggered: { clickTarget.doubled = false; clickTarget.clicks = 0; }
                    }
                }
            }
        }
    }
}
