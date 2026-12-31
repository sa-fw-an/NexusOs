//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000

// Adjust this to make the app smaller or larger
//@ pragma Env QT_SCALE_FACTOR=1

import QtQuick
import QtQuick.Controls
import QtQuick.Window
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.settings

// Standalone fallback: `qs -p settings.qml` (NEXUS_SETTINGS_PAGE=<page> to pick the first page).
// Normally Settings runs inside the nexus shell (modules/settings/SettingsWindow.qml) via scripts/settings/open.sh.
ApplicationWindow {
    id: root
    visible: true
    onClosing: Qt.quit()
    title: "Settings"
    minimumWidth: 520
    minimumHeight: 500
    // clamp the default size to the work area (logical pixels)
    width: Math.round(Math.min(1100, Screen.desktopAvailableWidth * 0.8))
    height: Math.round(Math.min(750, Screen.desktopAvailableHeight * 0.85))
    color: Appearance.m3colors.m3background

    Component.onCompleted: {
        MaterialThemeLoader.reapplyTheme()
        Config.readWriteDelay = 0 // Settings app always only sets one var at a time so delay isn't needed
    }

    SettingsApp {
        id: app
        anchors.fill: parent
        initialPage: Quickshell.env("NEXUS_SETTINGS_PAGE") ?? ""
        onCloseRequested: root.close()
    }

    // `qs -p ~/.config/quickshell/nexus/settings.qml ipc call settings page Keyboard`
    Binding { target: SettingsHost; property: "app"; value: app }
    Connections { target: SettingsHost; function onPageAsked(name) { app.showPage(name); } }
    SettingsCalls {
        function page(name: string): string {
            return app.showPage(name) ? "ok" : "unknown page";
        }
        function close(): void {
            root.close();
        }
    }
}
