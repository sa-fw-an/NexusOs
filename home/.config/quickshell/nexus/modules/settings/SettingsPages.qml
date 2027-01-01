pragma Singleton
import QtQuick
import Quickshell

// NexusOS Settings pages. `component` is relative to modules/settings/.
Singleton {
    // true when Settings runs inside the nexus shell (SettingsWindow.qml sets it); false in the
    // standalone `qs -p settings.qml` fallback, where pages must not touch shell services such as Notifications
    // (that would start a second notification server) and use IPC instead.
    property bool inShell: false
    // Collapsible sidebar groups, in the order they first appear in `list`. A page without `section` is a
    // top-level entry. `hidden` pages are reachable by name/alias/search only (e.g. the System overview).
    property var sections: [
        { id: "personal", name: "Personalisation", icon: "palette" },
        { id: "desktop", name: "Desktop & apps", icon: "desktop_windows" },
        { id: "connect", name: "Connections", icon: "wifi" },
        { id: "devices", name: "Devices", icon: "devices" },
        { id: "input", name: "Input", icon: "keyboard" },
        { id: "security", name: "Privacy & security", icon: "shield" },
        { id: "system", name: "System", icon: "settings" }
    ]

    // Sidebar entries. `keywords` feed the sidebar search; `aliases` are lower-case [a-z0-9] names for
    // `open.sh <page>` / `qs -c nexus ipc call settings open <page>`.
    property var list: [
        { name: "Wallpaper", icon: "wallpaper", section: "personal", component: "WallpaperConfig.qml",
          aliases: ["background", "wallpapers"],
          keywords: "wallpaper background picture image browse folder random" },
        { name: "Theme & colours", icon: "format_paint", section: "personal", component: "ThemeConfig.qml",
          aliases: ["appearance", "quick", "theme", "themes", "colors", "colours", "themecolors", "presets"],
          keywords: "dark light mode style accent color colour scheme preset catppuccin dracula rose pine nord gruvbox tokyo night everforest ink automatic sunset sunrise widget style colourful transparency terminal qt apps rounded screen corners" },
        { name: "Typography & motion", icon: "text_fields", section: "personal", component: "TypographyConfig.qml",
          aliases: ["fonts", "font", "typography", "motion", "animations"],
          keywords: "fonts font family typeface monospace animation motion speed reduce" },

        { name: "Top bar", icon: "toast", iconRotation: 180, section: "desktop", component: "TopBarConfig.qml",
          aliases: ["bar", "panel"],
          keywords: "bar panel position auto hide workspaces desktops tray buttons weather tooltips" },
        { name: "Desktop", icon: "desktop_windows", section: "desktop", component: "DesktopConfig.qml",
          aliases: ["interface", "dock", "widgets", "widgetstore", "store", "skin", "desktopwidgets"],
          keywords: "clock widget weather dock overview dashboard corners osd overlay screenshot recording parallax desktop grid workspace overview" },
        { name: "Multitasking", icon: "select_window", section: "desktop", component: "MultitaskingConfig.qml",
          keywords: "hot corner workspaces desktops focus follows mouse resize windows alt tab switching" },
        { name: "Notifications", icon: "notifications", section: "desktop", component: "NotificationsConfig.qml",
          keywords: "do not disturb dnd pop-ups banners apps mute timeout" },
        { name: "Search", icon: "search", section: "desktop", component: "SearchConfig.qml",
          aliases: ["spotlight"],
          keywords: "spotlight launcher files folders web search engine calculator prefixes" },
        { name: "Apps", icon: "apps", section: "desktop", component: "AppsConfig.qml",
          keywords: "default apps browser mail music video photos files terminal text editor startup autostart appimage store software install uninstall" },
        { name: "Screen time", icon: "hourglass", section: "desktop", component: "ScreenTimeConfig.qml",
          aliases: ["screentime", "usage", "appusage"],
          keywords: "usage time spent hours apps day week statistics limit timer wellbeing digital habits exclude privacy" },

        { name: "Wi-Fi", icon: "wifi", section: "connect", component: "WifiConfig.qml",
          keywords: "wireless network internet hotspot hidden saved password airplane" },
        { name: "Network", icon: "lan", section: "connect", component: "NetworkConfig.qml",
          keywords: "wired ethernet vpn wireguard openvpn proxy" },
        { name: "Bluetooth", icon: "bluetooth", section: "connect", component: "BluetoothConfig.qml",
          keywords: "devices pair headphones speaker mouse keyboard" },
        { name: "Calendars", icon: "calendar_month", section: "connect", component: "CalendarsConfig.qml",
          aliases: ["calendar", "calendarsync", "events", "agenda"],
          keywords: "calendar events appointments meetings agenda google outlook icloud nextcloud proton ical ics webcal subscribe sync link reminder" },

        { name: "Displays", icon: "monitor", section: "devices", component: "DisplaysConfig.qml",
          keywords: "screen monitor resolution refresh rate scale orientation rotate night light brightness" },
        { name: "Sound", icon: "volume_up", section: "devices", component: "SoundConfig.qml",
          keywords: "audio volume output input microphone speakers balance apps alerts" },
        { name: "Printers", icon: "print", section: "devices", component: "PrintersConfig.qml",
          aliases: ["printer", "printing", "print"],
          keywords: "printer print scanner paper queue cups network usb toner ink" },
        { name: "Power", icon: "battery_android_full", section: "devices", component: "PowerConfig.qml",
          keywords: "battery power mode profile performance saver suspend sleep screen blank lid" },

        { name: "Mouse & touchpad", icon: "mouse", section: "input", component: "MouseConfig.qml",
          aliases: ["mouse", "touchpad", "trackpad"],
          keywords: "pointer speed acceleration scroll natural tap click drag touchpad trackpad touchscreen primary button left handed" },
        { name: "Keyboard", icon: "keyboard", section: "input", component: "KeyboardConfig.qml",
          keywords: "layout input source language repeat delay rate num lock caps lock compose typing" },
        { name: "Gestures", icon: "swipe", section: "input", component: "GesturesConfig.qml",
          keywords: "swipe fingers mission control workspaces desktops touchpad trackpad pinch spread tap three four flick volume brightness" },
        { name: "Keyboard shortcuts", icon: "keyboard_command_key", section: "input", component: "ShortcutsConfig.qml",
          aliases: ["shortcuts", "keybinds"],
          keywords: "keybinds keyboard shortcuts hotkeys bindings launch app command" },

        { name: "Accessibility", icon: "accessibility_new", component: "AccessibilityConfig.qml",
          keywords: "large text contrast animation cursor size zoom magnifier screen reader blink" },

        { name: "Screen lock & privacy", icon: "lock", section: "security", component: "PrivacyConfig.qml",
          aliases: ["privacy", "lock", "lockscreen", "security", "privacysecurity", "screenlock"],
          keywords: "screen lock lock screen location history trash clipboard camera microphone keyring hyprlock work safety" },
        { name: "Fingerprint", icon: "fingerprint", section: "security", backTo: "Screen lock & privacy", component: "FingerprintConfig.qml",
          aliases: ["fingerprints", "fprint"],
          keywords: "fingerprint finger touch sensor biometric unlock enroll add remove" },

        { name: "System", icon: "settings", section: "system", hidden: true, component: "SystemConfig.qml",
          keywords: "region language date time users sharing about advanced" },
        { name: "Updates", icon: "system_update", section: "system", component: "UpdatesConfig.qml",
          aliases: ["update", "upgrade", "packages"],
          keywords: "update upgrade packages pacman aur yay kernel restart reboot plugins news repair lock keys signature mirror servers damaged pacnew" },
        { name: "Recovery", icon: "history", section: "system", component: "recovery/RecoveryConfig.qml",
          aliases: ["restore", "snapshots", "previousversions", "goback", "filehistory"],
          keywords: "restore recover previous versions file history snapshot snapshots go back earlier state undo deleted time machine rollback backup restore point reset" },
        { name: "About", icon: "info", section: "system", component: "About.qml",
          keywords: "version system device hardware legal notices license" },
        { name: "Users", icon: "person", section: "system", component: "UsersConfig.qml",
          aliases: ["user", "account", "profile"], keywords: "account name picture avatar password" },
        { name: "Date & time", icon: "schedule", section: "system", component: "DateTimeConfig.qml",
          aliases: ["datetime", "time", "date"], keywords: "time zone timezone clock 24-hour 12-hour ntp automatic seconds" },
        { name: "Region & language", icon: "language", section: "system", component: "RegionConfig.qml",
          aliases: ["region", "language"], keywords: "language locale formats calendar date format translation" },
        { name: "Sharing", icon: "share", section: "system", component: "SharingConfig.qml",
          keywords: "localsend airdrop nearby send files device name hostname ssh secure shell remote login" },
        { name: "Advanced", icon: "construction", section: "system", component: "AdvancedSettings.qml",
          keywords: "config file json ai assistant cheat sheet translation song recognition user agent resources" }
    ]
}
