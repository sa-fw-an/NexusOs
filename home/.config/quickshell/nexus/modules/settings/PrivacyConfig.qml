import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.settings.components

SettingsPage {
    id: page
    title: Translation.tr("Screen lock & privacy")

    readonly property var hs: HyprSettings
    readonly property bool standardLock: Config.options.lock.face === "standard" || Setups.lockFace === "" // these switches are for its parts
    property bool rememberRecent: true
    property string message: ""

    Runner { id: runner }
    Component.onCompleted: runner.run(["gsettings", "get", "org.gnome.desktop.privacy", "remember-recent-files"], (c, out) => page.rememberRecent = out.trim() !== "false")

    readonly property var lockOptions: [
        // the same steps as Power > Screen blank ("Never" is the Automatic screen lock switch above)
        { label: Translation.tr("1 minute"), value: 60 }, { label: Translation.tr("2 minutes"), value: 120 }, { label: Translation.tr("3 minutes"), value: 180 },
        { label: Translation.tr("5 minutes"), value: 300 }, { label: Translation.tr("10 minutes"), value: 600 }, { label: Translation.tr("15 minutes"), value: 900 },
        { label: Translation.tr("20 minutes"), value: 1200 }, { label: Translation.tr("30 minutes"), value: 1800 }, { label: Translation.tr("1 hour"), value: 3600 }
    ]

    SettingsGroup {
        title: Translation.tr("Screen lock")
        SettingsSwitchRow {
            title: Translation.tr("Automatic screen lock")
            subtitle: Translation.tr("Lock the screen after a period of inactivity.")
            checked: page.hs.idle.lock > 0
            property int before: 300 // switched off and on again: the same time
            onToggled: v => { if (!v) before = page.hs.idle.lock; page.hs.setIdle("lock", v ? before : 0); }
        }
        SettingsRow {
            visible: page.hs.idle.lock > 0
            title: Translation.tr("Lock after")
            SettingsComboBox {
                implicitWidth: 180
                options: page.lockOptions.some(o => o.value === page.hs.idle.lock) ? page.lockOptions
                    : page.lockOptions.concat([{ label: Translation.tr("%1 minutes").arg(Math.round(page.hs.idle.lock / 60)), value: page.hs.idle.lock }])
                current: page.hs.idle.lock
                onSelected: v => page.hs.setIdle("lock", v)
            }
        }
        SettingsSwitchRow {
            title: Translation.tr("Lock before sleep")
            checked: page.hs.idle.lockOnSuspend
            onToggled: v => page.hs.setIdle("lockOnSuspend", v)
        }
        CfgSwitch {
            title: Translation.tr("Lock when logging in")
            // on a computer that signs in by itself (autologin) this switch is the only password at startup
            subtitle: Config.options.lock.launchOnStartup
                ? Translation.tr("The desktop starts locked and asks for your password.")
                : Translation.tr("Off: if this computer signs in by itself, anyone who turns it on gets your desktop without a password.")
            path: "lock.launchOnStartup"
        }
        CfgSwitch {
            title: Translation.tr("Unlock the keyring too")
            subtitle: Translation.tr("Browsers and other apps can use saved passwords right away.")
            path: "lock.security.unlockKeyring"
        }
        CfgSwitch {
            title: Translation.tr("Ask for the password to shut down or restart")
            subtitle: Translation.tr("From the lock screen.")
            path: "lock.security.requirePasswordToPower"
        }
        CfgSwitch {
            title: Translation.tr("Use Hyprlock")
            subtitle: Translation.tr("Locks with Hyprlock instead of the NexusOS lock screen. The look and glance settings below don't apply to it.")
            path: "lock.useHyprlock"
        }
        SettingsRow {
            title: Translation.tr("Fingerprint")
            subtitle: Translation.tr("Unlock with a touch, add or remove fingers")
            clickable: true
            showChevron: true
            onClicked: HyprSettings.navigateTo("Fingerprint")
        }
    }

    SettingsGroup {
        title: Translation.tr("Lock screen look")
        CfgSegmented {
            title: Translation.tr("Lock screen")
            subtitle: Translation.tr("Match it to your desktop setup, or always use the standard one.")
            path: "lock.face"
            options: [{ label: Translation.tr("Match the setup"), value: "match" }, { label: Translation.tr("Standard"), value: "standard" }]
        }
        CfgSwitch { visible: page.standardLock; title: Translation.tr("Centre the clock"); path: "lock.centerClock" }
        CfgSwitch { visible: page.standardLock; title: Translation.tr("Show “Locked”"); path: "lock.showLockedText" }
        CfgSwitch { visible: page.standardLock; title: Translation.tr("Varied shapes for password characters"); path: "lock.materialShapeChars" }
        CfgSwitch { title: Translation.tr("Blur the wallpaper"); path: "lock.blur.enable" }
        CfgSwitch {
            title: Translation.tr("Animations")
            subtitle: Translation.tr("The lock screen rises in when locking and lifts away when unlocking.")
            path: "lock.animations"
        }
        CfgSwitch { visible: page.standardLock; title: Translation.tr("Show the NexusOS name"); path: "lock.showWordmark" }
        CfgSlider {
            visible: Config.options.lock.blur.enable
            title: Translation.tr("Extra wallpaper zoom")
            path: "lock.blur.extraZoom"
            factor: 100; unit: "%"
            from: 100; to: 150; stepSize: 1; defaultValue: 110
        }
    }

    // the lock glance options existed in config.json (lock.widgets.*) but had no switches
    // (macOS Lock Screen settings, GNOME "show on the lock screen").
    SettingsGroup {
        title: Translation.tr("On the lock screen")
        description: Translation.tr("What the lock screen shows before you unlock.")
        CfgSwitch {
            title: Translation.tr("Media controls")
            subtitle: Translation.tr("The song that's playing, with play, pause and next.")
            path: "lock.widgets.media"
        }
        CfgSwitch { title: Translation.tr("Weather"); path: "lock.widgets.weather" }
        CfgSwitch { title: Translation.tr("Battery"); path: "lock.widgets.battery" }
        CfgSwitch {
            title: Translation.tr("Remote sessions")
            subtitle: Translation.tr("Says when someone is connected over SSH or remote desktop.")
            path: "lock.widgets.remoteSessions"
        }
        SettingsRow {
            title: Translation.tr("Notifications")
            subtitle: Translation.tr("Set in Notifications.")
            clickable: true
            showChevron: true
            onClicked: HyprSettings.navigateTo("Notifications")
        }
    }

    SettingsGroup {
        title: Translation.tr("Location")
        SettingsSwitchRow {
            title: Translation.tr("Location services")
            subtitle: Translation.tr("Lets the weather use your approximate location. When off, the city in Desktop › Weather is used.")
            checked: Config.options.bar.weather.enableGPS
            onToggled: v => Config.options.bar.weather.enableGPS = v
        }
    }

    SettingsGroup {
        title: Translation.tr("Camera and microphone")
        SettingsRow {
            title: Translation.tr("Usage indicators")
            subtitle: Translation.tr("An icon appears in the top bar while an app uses the microphone, camera or screen sharing.")
            dimmed: false // says how it is; nothing to switch
            StyledText {
                text: Translation.tr("Always on")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
        }
    }

    SettingsGroup {
        title: Translation.tr("History and trash")
        SettingsSwitchRow {
            title: Translation.tr("File history")
            subtitle: Translation.tr("Apps remember the files you opened recently.")
            checked: page.rememberRecent
            onToggled: v => {
                page.rememberRecent = v;
                runner.run(["gsettings", "set", "org.gnome.desktop.privacy", "remember-recent-files", v ? "true" : "false"], code => {
                    if (code === 0) return;
                    page.rememberRecent = !v;
                    page.message = Translation.tr("This setting couldn't be changed.");
                });
            }
        }
        SettingsRow {
            title: Translation.tr("Clear file history")
            SettingsButton {
                label: Translation.tr("Clear")
                destructive: true
                onClicked: confirmClear.ask("files") // irreversible, so it asks first (GNOME "Clear History?")
            }
        }
        SettingsRow {
            title: Translation.tr("Clear clipboard history")
            SettingsButton {
                label: Translation.tr("Clear")
                destructive: true
                onClicked: confirmClear.ask("clipboard")
            }
        }
        SettingsRow {
            title: Translation.tr("Empty trash")
            SettingsButton {
                label: Translation.tr("Empty")
                destructive: true
                onClicked: confirmTrash.open()
            }
        }
        SettingsRow {
            visible: page.message.length > 0
            title: page.message
            minHeight: 44
        }
    }

    SettingsDialog { // clearing file or clipboard history ran at once, with no way back
        id: confirmClear
        property string what: "files"
        function ask(w) {
            confirmClear.what = w;
            confirmClear.open();
        }
        title: what === "clipboard" ? Translation.tr("Clear clipboard history?") : Translation.tr("Clear file history?")
        description: what === "clipboard"
            ? Translation.tr("Everything you copied is removed for good. Pinned items stay.")
            : Translation.tr("Apps forget which files you opened recently. The files themselves stay.")
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Cancel"); onClicked: confirmClear.close() },
            SettingsButton {
                label: Translation.tr("Clear history")
                destructive: true
                onClicked: {
                    if (confirmClear.what === "clipboard")
                        runner.act(["bash", "-c", "cliphist wipe && wl-copy --clear && { qs -c nexus ipc call cliphistService update >/dev/null 2>&1; true; }"],
                            code => page.message = code === 0 ? Translation.tr("Clipboard history cleared.") : Translation.tr("The clipboard history couldn't be cleared."));
                    else
                        runner.act(["bash", "-c", "rm -f \"$HOME/.local/share/recently-used.xbel\""], code => page.message = code === 0 ? Translation.tr("File history cleared.") : Translation.tr("The file history couldn't be cleared."));
                    confirmClear.close();
                }
            }
        ]
    }

    SettingsDialog {
        id: confirmTrash
        title: Translation.tr("Empty the trash?")
        description: Translation.tr("All items in the trash will be permanently deleted.")
        buttons: [
            Item { Layout.fillWidth: true },
            SettingsButton { label: Translation.tr("Cancel"); onClicked: confirmTrash.close() },
            SettingsButton {
                label: Translation.tr("Empty trash")
                destructive: true // GNOME / macOS style an irreversible delete in red, not as the suggested action
                onClicked: {
                    runner.act(["gio", "trash", "--empty"], code => page.message = code === 0 ? Translation.tr("Trash emptied.") : Translation.tr("The trash couldn't be emptied."));
                    confirmTrash.close();
                }
            }
        ]
    }
}
