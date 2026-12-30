import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.act
import qs.modules.settings.components

SettingsPage {
    id: page
    title: Translation.tr("Accessibility")

    readonly property var hs: HyprSettings
    property real textScale: 1
    property int cursorSize: 24
    property string cursorTheme: "Bibata-Modern-Classic"
    property bool highContrast: false
    property bool cursorBlink: true
    property bool orca: false // Orca running (GNOME Settings › Accessibility › Screen Reader)
    property bool screenReader: true // AT-SPI for apps; off = ~/.config/nexusos/a11y-off (read by hypr/custom/env.lua)

    // Super+Plus / Super+Minus change the zoom inside Hyprland (keybinds.lua) and tell nobody, so the slider
    // kept its old value. While this page shows, read it back with one `hyprctl getoption` every 1.5 s.
    property real liveZoom: 0
    property real zoomMovedAt: 0
    property real orcaToggledAt: 0
    property bool statusShapes: false // org.gnome.desktop.a11y.interface show-status-shapes (GNOME 47+)
    Runner { id: zoomRunner }
    Timer {
        interval: 1500; repeat: true; triggeredOnStart: true
        running: page.visible && (page.Window.window?.visible ?? false)
        // the same poll re-reads whether Orca runs (Orca quit with Insert+Q left the switch on)
        onTriggered: zoomRunner.run(["bash", "-c", "pgrep -x orca >/dev/null && echo orca || echo none; hyprctl getoption cursor:zoom_factor -j"], (c, out) => {
            const nl = out.indexOf("\n");
            if (Date.now() - page.orcaToggledAt > 3000) page.orca = out.slice(0, nl).trim() === "orca";
            out = out.slice(nl + 1);
            if (Date.now() - page.zoomMovedAt < 1500) return; // a drag is newer than this answer
            try {
                const z = JSON.parse(out).float;
                if (typeof z === "number" && !isNaN(z)) page.liveZoom = Math.round(z * 10) / 10;
            } catch (e) {}
        })
    }

    Runner { id: runner }
    Component.onCompleted: runner.run(["bash", "-c", [
        "echo \"$(gsettings get org.gnome.desktop.interface text-scaling-factor)\"",
        "echo \"$(gsettings get org.gnome.desktop.interface cursor-size)\"",
        "echo \"$(gsettings get org.gnome.desktop.interface cursor-theme)\"",
        "echo \"$(gsettings get org.gnome.desktop.a11y.interface high-contrast)\"",
        "echo \"$(gsettings get org.gnome.desktop.interface cursor-blink)\"",
        "test -e ~/.config/nexusos/a11y-off && echo off || echo on",
        "pgrep -x orca >/dev/null && echo orca || echo none",
        "echo \"$(gsettings get org.gnome.desktop.a11y.interface show-status-shapes)\""].join("; ")], (c, out) => {
        const l = out.split("\n"); // a value this computer does not know is an empty line
        page.textScale = Number(l[0]) || 1;
        page.cursorSize = Number(l[1]) || 24;
        page.cursorTheme = (l[2] ?? "").replace(/'/g, "") || page.cursorTheme;
        page.highContrast = l[3] === "true";
        page.cursorBlink = l[4] !== "false";
        page.screenReader = l[5] !== "off";
        page.orca = l[6] === "orca";
        page.statusShapes = l[7] === "true";
    })
    function change(cmd, failed) {
        runner.act(cmd, (code, out, err) => {
            if (code === 0) return;
            failed?.();
            Act.say(Translation.tr("This setting couldn't be changed."), err.trim().split("\n").pop());
        });
    }
    function gset(schema, key, value) {
        page.change(["gsettings", "set", schema, key, `${value}`]);
    }

    SettingsGroup {
        title: Translation.tr("Seeing")
        // GNOME's Screen Reader switch = org.gnome.desktop.a11y.applications screen-reader-enabled
        // + Orca (Orca follows that key and exits when it turns off). Speech: speech-dispatcher + espeak-ng.
        SettingsSwitchRow {
            title: Translation.tr("Screen reader")
            subtitle: !page.screenReader ? Translation.tr("Turn on screen reader support below first.")
                : Translation.tr("Orca reads the focused item aloud. Orca's own settings: Insert+Space while it runs.")
            enabled: page.screenReader
            checked: page.orca
            onToggled: v => {
                page.orca = v;
                page.orcaToggledAt = Date.now();
                page.change(["bash", "-c", v
                    ? "command -v orca >/dev/null || { echo \"Orca isn't installed.\" >&2; exit 127; }; gsettings set org.gnome.desktop.a11y.applications screen-reader-enabled true; pgrep -x orca >/dev/null || setsid -f orca --replace >/dev/null 2>&1"
                    : "gsettings set org.gnome.desktop.a11y.applications screen-reader-enabled false; sleep 1; pkill -x orca; true"], () => page.orca = false);
            }
        }
        SettingsSwitchRow {
            title: Translation.tr("Screen reader support")
            subtitle: Translation.tr("Lets Orca and other assistive tools read apps. Apps opened from now on follow the change; all apps after the next sign-in.")
            checked: page.screenReader
            onToggled: v => {
                page.screenReader = v;
                runner.run(["bash", "-c", v
                    ? "rm -f ~/.config/nexusos/a11y-off; hyprctl eval 'hl.env(\"NO_AT_BRIDGE\", \"0\"); hl.env(\"GTK_A11Y\", \"atspi\")'"
                    : "touch ~/.config/nexusos/a11y-off; hyprctl eval 'hl.env(\"NO_AT_BRIDGE\", \"1\"); hl.env(\"GTK_A11Y\", \"none\")'"]);
            }
        }
        SettingsSwitchRow {
            title: Translation.tr("Large text")
            subtitle: Translation.tr("Makes text in apps and in the shell 25% bigger.")
            checked: page.textScale > 1.01 || (Config.options.appearance.fontScale ?? 1) > 1.01
            onToggled: v => {
                page.textScale = v ? 1.25 : 1;
                // Qt apps get their font from a file, which nexus-qt.py writes from the same key
                runner.run(["bash", "-c", `gsettings set org.gnome.desktop.interface text-scaling-factor ${page.textScale}; python3 ~/.config/nexusos/theme/nexus-qt.py`]);
                Config.options.appearance.fontScale = v ? 1.25 : 1; // the shell (Appearance.fontScale, tokens.json)
            }
        }
        SettingsSwitchRow {
            title: Translation.tr("High contrast")
            subtitle: Translation.tr("Stronger text, lines and edges in NexusOS and in most apps.")
            checked: page.highContrast
            onToggled: v => {
                page.highContrast = v;
                Appearance.highContrast = v; // at once; the loader reads the key as well
                // GTK 4 / libadwaita apps follow the key through the settings portal; GTK 3 apps only follow
                // their theme, which nexus-gtk3.py makes from the same key (switchwall.sh too, when light / dark changes).
                runner.run(["bash", "-c", `gsettings set org.gnome.desktop.a11y.interface high-contrast ${v ? "true" : "false"}; python3 ~/.config/nexusos/theme/nexus-gtk3.py`]);
            }
        }
        SettingsSwitchRow { // GNOME 47 Accessibility > Seeing > Status shapes (colour is not the only on/off cue)
            title: Translation.tr("On/off shapes")
            subtitle: Translation.tr("Adds I and O marks to switches in apps, so on and off don't rely on colour.")
            checked: page.statusShapes
            onToggled: v => {
                page.statusShapes = v;
                page.gset("org.gnome.desktop.a11y.interface", "show-status-shapes", v);
            }
        }
        SettingsSwitchRow {
            title: Translation.tr("Reduce motion")
            subtitle: Translation.tr("Removes movement in the shell, windows and apps; short fades stay.")
            // same source as Typography & motion > Reduce motion (Config); HyprSettings pushes it on
            checked: Config.options.appearance.motion?.reduce ?? false
            onToggled: v => page.hs.setReduceMotion(v)
        }
        SettingsRow {
            title: Translation.tr("Cursor size")
            SettingsSegmented {
                options: [{ label: Translation.tr("Default"), value: 24 }, { label: Translation.tr("Medium"), value: 32 }, { label: Translation.tr("Large"), value: 48 }, { label: Translation.tr("Larger"), value: 64 }]
                currentValue: page.cursorSize
                onSelected: v => {
                    page.cursorSize = v;
                    page.gset("org.gnome.desktop.interface", "cursor-size", v);
                    page.hs.setCursor(page.cursorTheme, v);
                }
            }
        }
        SettingsSliderRow {
            title: Translation.tr("Zoom")
            subtitle: Translation.tr("Magnifies the area around the pointer. Super+Plus and Super+Minus also zoom.")
            from: 1; to: 4; stepSize: 0.1; defaultValue: 1
            fromLabel: Translation.tr("Off"); toLabel: "4×"
            formatValue: v => v <= 1.01 ? Translation.tr("Off") : `${v.toFixed(1)}×`
            // applied now (setLive) and saved for the next login (HyprSettings.set), like GNOME's;
            // the live value wins so Super+Plus / Super+Minus changes show here
            value: page.liveZoom > 0 ? page.liveZoom : (page.hs.live?.options?.["cursor.zoom_factor"] ?? page.hs.value("cursor.zoom_factor", 1))
            onMoved: v => {
                const z = Math.round(v * 10) / 10;
                page.zoomMovedAt = Date.now();
                page.liveZoom = z;
                page.hs.setLive("cursor.zoom_factor", z);
                page.hs.set("cursor.zoom_factor", z);
            }
        }
    }

    SettingsGroup { // Windows Accessibility > Visual effects > "Dismiss notifications after"; same value as Notifications
        title: Translation.tr("Reading time")
        CfgSlider {
            title: Translation.tr("Show notifications for")
            subtitle: Translation.tr("How long pop-ups and their glances in the top bar stay. Pointing at a pop-up keeps it open.")
            path: "notifications.timeout"
            factor: 0.001
            unit: " s"
            from: 1; to: 60; stepSize: 1; defaultValue: 7
        }
    }

    SettingsGroup {
        title: Translation.tr("Typing")
        SettingsSwitchRow {
            title: Translation.tr("Blinking text cursor")
            checked: page.cursorBlink
            onToggled: v => {
                page.cursorBlink = v;
                page.gset("org.gnome.desktop.interface", "cursor-blink", v);
            }
        }
        SettingsSwitchRow {
            title: Translation.tr("Hide the pointer while typing")
            checked: !!page.hs.value("cursor.hide_on_key_press", false)
            onToggled: v => page.hs.set("cursor.hide_on_key_press", v)
        }
        SettingsRow {
            title: Translation.tr("Repeat keys")
            subtitle: Translation.tr("Delay and speed are in Keyboard.")
            clickable: true
            showChevron: true
            onClicked: page.hs.navigateTo("Keyboard")
        }
    }
}
