# Credits

NexusOS stands on other people's work. This file names every project that code, values or ideas came from, with its licence and what was taken.
Paths without a prefix are in `~/.config/quickshell/nexus/`. The full licence texts are in `LICENSE` and `THIRD-PARTY-NOTICES.md` of the repository.

"Copied" and "adapted" mean that code or values from the project are in the file. "Idea" means that only the behaviour or the approach was followed.

## Projects whose code is in NexusOS

### end-4/dots-hyprland (illogical-impulse)
<https://github.com/end-4/dots-hyprland> · GPL-3.0 · commit cbd6bd02f80547431d0e68b095f1d3ae4aeab201

The base of the main shell, of the Hyprland defaults in `~/.config/hypr/hyprland/`, of `~/.config/hypr/hyprlock/` (with `check-capslock.sh` and `status.sh`),
of the matugen templates, and of the settings for fuzzel, kitty, fish, wlogout and other programs. Also the default wallpaper. Later additions:
- Fixes proposed in its issues: #3564 (`services/HyprlandData.qml`), #3508 (`services/AppSearch.qml`), #3565 (`services/Cliphist.qml`), #2828 (`services/Brightness.qml`),
  #2152 (blur the lock screen picture once), #3757 (load the overview when needed).
- Adapted: overlay per screen and window previews in Mission Control (`Overview.qml`, `OverviewWindow.qml`), `StyledListView` list transitions, notification expanding (`NotificationItem.qml`, `NotificationListView.qml`),
  the manual override of the Do Not Disturb schedule (`Hyprsunset.qml`), the game mode tile (`GameModeToggle.qml`), `scripts/videos/record.sh`, the region selector,
  the tray menu (`SysTrayMenu.qml`), Wi-Fi password entry (`WifiNetworkItem`), window sizes per app in the Hyprland rules.

### Caelestia
<https://github.com/caelestia-dots/shell> · GPL-3.0 · commit 466aaaf5bc9ce2adf73e590ca0f8f45f69d7f2a3

- Copied with changes: `modules/common/motion/Anim.qml` and `CAnim.qml` (also in Spotlight, Mission Control and `~/.config/nexusos/shared-qml/`), from `components/Anim.qml` and `CAnim.qml`;
  the motion curves and duration names in `modules/common/Appearance.qml` (`tokens.hpp`); `modules/common/Icons.qml`, `modules/common/widgets/DirectoryIcon.qml`,
  `services/Brightness.qml`; parts of `services/Network.qml`.
- Adapted: `services/HyprlandData.qml` (`Hypr.qml`), `services/core/ServiceRef.qml` (`Ref.qml`, `serviceref.cpp`), `services/core/Screens.qml`, `modules/common/widgets/states/HoverLayer.qml`
  (`StateLayer.qml`), `modules/common/models/AnimatedTabIndexPair.qml` (`ActiveIndicator.qml`), `modules/common/panelmotion/PanelMotion.qml` (dashboard and session `Wrapper.qml`),
  `modules/common/widgets/notifications/NotificationCard.qml` and the exit of notifications (`Notification.qml`, `Content.qml`, `NotifGroupList.qml`),
  `modules/ii/onScreenDisplay/` (`osd/Wrapper.qml`), `modules/ii/sessionScreen/PowerCookie.qml` (`session/Content.qml`), the active window title in the bar (`ActiveWindow.qml`),
  the media card and Dashboard media tab (`Media.qml`), Bluetooth and network pages in Settings (`NetworkList.qml`, `BluetoothPairing.qml`, `NetworkDetailPage.qml`),
  the icon grade on dark surfaces (`MaterialIcon`), the qmllint setup of `nexus-lint` (`.qmllint.ini`, `lint.yml`).
- Copied with changes, from commit 84a08ca45e2e9d1ad65080a50048d206e61a2804: the frame, bar, dashboard, volume display, session drawer and lock screen of the setup `setups/fluid/`
  (`plugin/src/Caelestia/Blobs`, `modules/{drawers,bar,dashboard,osd,session,lock}`, `components/controls/FilledSlider.qml`, `utils/Icons.qml`).
- Ideas: opening and closing of the launcher (`launcher/Wrapper.qml`, `AppList.qml`, `ContentList.qml`), one process with drawers, per-screen settings (`GlobalConfig.forScreen`),
  live rules through `hyprextras`, held items in lists (`ListEditor.qml`), previews built late (`AnimLoader.qml`), saving notifications (`Notifs.qml`, `notifdata.cpp`), `Audio.qml`, `Time.qml`,
  `Weather.qml`, `Wallpapers.qml`, `Recorder.qml`, corner and spacing scales (`appearanceconfig.hpp`), lock screen checks (`Pam.qml`), `NotifDock.qml`, counting frames per window (#2376).

### iNiR
<https://github.com/snowarch/iNiR> · GPL-3.0 · commit 7e2ae48f2a32f8473d7edbf36de0401e399c1062

The desktop setups Glass Island, Night Glass and Terminal are based on iNiR by snowarch. Copied with changes: its iris, nihil and ansi families with their lock screens and the glass and gauge
shaders, in `setups/glass-island/`, `setups/night-glass/` and `setups/terminal/`. The weather drawings in `setups/terminal/Skies.js` are Igor Chubin's (<https://github.com/chubin/wttr.in>, Apache-2.0).

### end4-pC
<https://github.com/pctrade/end4-pC> · GPL-3.0 · commit fdbcc083bc524ee8ec14251916740892ec7676c5

Copied with changes: the centred wallpaper, the desktop widgets with their cards, shapes and sound bars, and the lyrics script, in the setups `setups/shapes/` and `setups/cosy/`.

### impasto
<https://github.com/andreumassanet/impasto> · GPL-3.0 · commit 311b808afaef4f5eb729fbbd4df8ed7e1db77bdb

Copied with changes: the sticker, analogue and modern widgets, the island, the bar and the lock screen (`theme`, `components`, `desktop/faces`, `bar`, `lock`), in the setup `setups/stickers/`.

### caelestia-desktop-hud
<https://github.com/atheon006/caelestia-desktop-hud> · GPL-3.0 · commit 284fd6429c2f230a981f4d4b1fcf7f67b1148c81

Copied with changes: the desktop widgets and the clock (`modules/background/`), in the setup `setups/hud/`.

### DankMaterialShell / dux-shell and dux-qml-common
<https://github.com/AvengeMedia/DankMaterialShell> (now <https://github.com/duxlabs-dev/dux-shell>) · MIT, Copyright (c) 2025 Avenge Media LLC · commits 283fad488170e01d8eabf07133eed9677c1f3bda and 3975356d2919ac06780d3447e895e84b56b26be3
<https://github.com/duxlabs-dev/dux-qml-common> · MIT · commit ae0ca2c392eb526c57e1e66a2a2598a5a235e822

DankMaterialShell was relicensed from GPL-3.0 to MIT on 2025-12-11; the commits used are MIT.
- Copied with changes: `~/.config/quickshell/spotlight/SearchMatch.js` (`SearchMatch.js`), the spacing scale and reduced motion in `modules/common/Appearance.qml` (`Theme.qml`).
- Adapted: `modules/ii/dock/preview/DockWindowPreview.qml` (`DockWindowPreview.qml`, `ApplicationStrip.qml`), `modules/common/widgets/states/FocusRing.qml` (`FocusRing.qml`),
  `modules/common/widgets/surface/SettingsTextField.qml` (`DTextField.qml`), the font picker (`Fonts.qml`), type sizes (`Theme.qml`), springs and fades (`SpringMotion.qml`, `FadePresence.qml`),
  `scripts/settings/extract_settings_index.py` and the search in Settings (`SettingsSearchService.qml`), `services/ResourceUsage.qml` and `ServiceRef.qml` (`DgopService.qml`, `WeatherService.qml`, `WeatherOverviewCard.qml`),
  search timing and keys in Spotlight (`Controller.qml`, `LauncherKeybinds.js`, `TileItem.qml`), the file preview (`FileLauncherPreview.qml`),
  Dashboard tiles and empty states (`CcTile.qml`, `CcMetrics.qml`, `CcPageEdge.qml`, `CcEmptyState.qml`, `CcTileGrid.qml`), the Widget Store search (`CcWidgetLibrary.qml`),
  the power card and screen-reader names (`BatteryPowerProfile.qml`, `BatteryPopoutContent.qml`, `DFab.qml`, `SettingsDropdownRow.qml`),
  muting and Do Not Disturb for a time (`NotificationActions.qml`, `DndPresets.qml`, `SettingsData.qml`, `SessionData.qml`), `nexus-qs-keeper` (`dms.service`),
  the app colours for VS Code and KDE (`vscode-color-theme-dark.json`, `kcolorscheme.colors`), the shellcheck list of `nexus-lint` (`.pre-commit-config.yaml`).
- Ideas: `HyprlandOverview.qml`, `PowerMenuContent.qml`, `NotificationService.qml`, `NotificationCenterPopout.qml`, `DockContextMenu.qml`, `DockAppButton.qml`, `DIslandSurface.qml`, `BlurService.qml`,
  `BatteryService.qml`, `PopoutService.qml`, `ClipboardService.qml`, `DSearchService.qml`, `PipewireAudioBackend.qml`, `SystemUpdate.qml`, `WifiPasswordModal`, `Pam.qml`, the Notepad, the media tab,
  and the desktop widget grid (`DesktopPluginGeometry.qml`, `DesktopPluginGridHint.qml`, `DesktopPluginWrapper.qml`).

### Omarchy
<https://github.com/basecamp/omarchy> · MIT, Copyright (c) David Heinemeier Hansson · commits 70a1063c4f0184e467b6dc121ae8bf58cebb4a40 and 3ea055a

- Adapted: `services/notifications/codes.js` (`shell/plugins/notifications/Detect.js`), QR codes in `ScreenshotAction.qml` (`omarchy-capture-qr`), `scripts/videos/record.sh` (`omarchy-capture-screenrecording`), `~/.config/nexusos/commands/uninstall-app.sh` and `eject-drives.sh` (`omarchy-pkg-remove`,
  `omarchy-drive-unmount`), `~/.local/bin/nexus-drive-automount` (`omarchy-drive-automount`), `nexus-atomic-write` (`omarchy-theme-set-qt`), `nexus-font-apply` (`omarchy-font-set`),
  `nexus-reminder` (`omarchy-reminder`), `nexus-smaller` (`omarchy-media-transcode`), `nexus-timezone` (`omarchy-network-suggest-timezone`), the memory settings in `nexus-qs-env` (`omarchy-launch-shell`, copied), `~/.config/nexusos/theme/nexus-vscode.py` (`omarchy-theme-set-vscode`),
  `nexus-btop.py` (`btop.theme.tpl`), `nexus-brave.sh` (`omarchy-theme-set-browser`, `omarchy-theme-set-browser-policy`), light and dark mode (`omarchy-theme-set-gnome`),
  right-to-left layout (`I18n.qml`, `TextField.qml`), `services/Network.qml` (network `Panel.qml`), window button rules (`workspace-modes.lua`, `helpers.lua`), the qmllint setup of `nexus-lint`.
- Ideas: trying a black display again in `~/.config/hypr/custom/displays.lua` (`omarchy-hyprland-monitor-watch`), free space and no sleep in `nexus-update` (`omarchy-update-requires-free-space`, `omarchy-update-stay-awake`), themes as one folder per theme, app refreshers and marker blocks (`omarchy-theme-set`, `omarchy-theme-set-templates`, `omarchy-theme-set-glass`, `omarchy-restart-terminal`, `omarchy-restart-btop`, `shell.toml.tpl`),
  one motion scale (`Style.qml`), fewer effects on battery (`omarchy-toggle-animations`), the recording button (`ScreenRecording.qml`), the text recognition notice (`omarchy-capture-text-extraction`),
  `Osd.qml`, `DockWindow`, portal, terminal, fontconfig, mpv and VS Code defaults (`omarchy-install-editor-vscode`), hidden desktop entries.

### CachyOS
<https://github.com/CachyOS>

- Ideas: a desktop of its own for games and windows that keep their size, in `~/.config/hypr/custom/fullscreen.lua` and `sizes.lua` (`cachyos-hypr-noctalia`, commit 6b77146), the notice after a long command (`cachyos-fish-config`),
  news, leftover settings files and services around an update (`cachy-update`), the repairs (`CachyOS-Welcome`), and an app installer with pictures (`packageinstaller`).

### Noctalia
<https://github.com/noctalia-dev/noctalia-shell> · MIT, Copyright (c) 2025 noctalia-dev · branch legacy-v4, commit f6c7c01bb3023e290a91fed130810f623fcdcc06, and the later C++ version

- Adapted: `services/lockkeys/LockKeys.qml` (`LockKeysService.qml`), wheel steps on workspaces and controls (`Workspace.qml`), clipboard loading and pasting in Spotlight (`ClipboardProvider.qml`, `LauncherCore.qml`,
  `ClipboardService.qml`), its app grid (`LauncherGridDelegate.qml`), the reset button on sliders (`NValueSlider.qml`), the font scale (`NText.qml`).
- Ideas: `EmojiProvider.qml`, `OSD.qml`, `Style.qml`, `LockScreenPanel.qml`, replies in notifications (`notification_toast.cpp`), buttons after a screenshot (`screenshot_service.cpp`), screen corners (`hot_corners.cpp`),
  fingerprint retry (`fingerprint_authenticator.cpp`).

### Hyprland and its plugins
<https://github.com/hyprwm/hyprland-plugins> · BSD-3-Clause, Copyright (c) 2023, Hypr Development

`~/src/nexus-hyprplugins/hyprbars/` is its hyprbars plugin with changes. `snapdrag` and `xdgminimize` are own plugins, written with the
[Hyprland](https://github.com/hyprwm/Hyprland) source (BSD-3-Clause) as the reference (`ForeignToplevelWlr.cpp`, `XDGShell.cpp`, `WaylandBackend.cpp`, `IKeyboard.cpp`, `VirtualKeyboard.cpp`).
Ideas from [hyprlock](https://github.com/hyprwm/hyprlock) (BSD-3-Clause, `Fingerprint.cpp`) and the Hyprland wiki.

<https://github.com/VirtCode/hypr-dynamic-cursors> · MIT, Copyright 2024 Virt · commit 244cf683175f43c4144c8131972b810deaa7b977

`~/src/nexus-hyprplugins/shakecursor/` is this plugin with changes: only the shake is used, Hyprland's own cursor functions run while the pointer has its normal size,
the timer stops when the pointer rests, and XCursor themes get a sharp large image.

### Smaller parts

| Part | From | Licence | Where |
|---|---|---|---|
| fuzzysort | <https://github.com/farzher/fuzzysort>, Copyright (c) 2018 Stephen Kamenar; its queue is after <https://github.com/lemire/FastPriorityQueue.js> | MIT; Apache-2.0 | `modules/common/functions/fuzzysort.js` |
| Kitty search | <https://github.com/trygveaa/kitty-kitten-search> | GPL-3.0 | `~/.config/kitty/search.py`, `scroll_mark.py` |
| Cava shaders | <https://github.com/karlstav/cava>; `orion_*.frag` by rezky_nightky | MIT | `~/.config/cava/shaders/` |
| Lock screen base | <https://github.com/quickshell-mirror/quickshell-examples>, through end-4 | none stated | `modules/common/panels/lock/LockScreen.qml`, `~/.config/quickshell/lock-standin/shell.qml` |
| Material shapes | AndroidX graphics-shapes, The Android Open Source Project, through end-4 | Apache-2.0 | `modules/common/widgets/shapes/` |
| Assistant with local agents | protocol after <https://github.com/agentclientprotocol/agent-client-protocol> (specification, no code); steps and permission cards after Zed's agent panel, chats after Noctalia's Assistant Panel (observed only) | Apache-2.0 | `services/assistant/`, `modules/ii/assistant/` |
| Material 3 state layers | <https://github.com/material-components/material-web> (`_md-sys-state.scss`, values) | Apache-2.0 | `modules/common/Appearance.qml` |
| VS Code syntax colours | <https://github.com/microsoft/vscode>, themes Dark Modern and Light Modern | MIT, Copyright (c) Microsoft Corporation | `~/.config/nexusos/theme/vscode/` |
| micro "simple" scheme (extended, not copied) | <https://github.com/zyedidia/micro> | MIT | `~/.config/micro/colorschemes/nexusos.micro` |
| Screen time | <https://github.com/andreumassanet/impasto> (`ScreenTimeService.qml`, `screentime.py`), <https://github.com/snowarch/iNiR> (`ScreenTime.qml`) | GPL-3.0 | `services/ScreenTime.qml`, `services/screenTime/usage.js` |
| Calendars | <https://github.com/snowarch/iNiR> (`CalendarSync.qml`), <https://github.com/andreumassanet/impasto> (`AgendaService.qml`) | GPL-3.0 | `services/CalendarEvents.qml` |
| Sunset times | NOAA General Solar Position formula | public domain | `modules/common/sun/SunTimes.js` |
| Colourfulness measure | Hasler and Süsstrunk, 2003, through end-4 | method | `scripts/colors/scheme_for_image.py` |

## Icons and fonts

| What | From | Licence | Where |
|---|---|---|---|
| Tela circle icons | <https://github.com/vinceliuice/Tela-circle-icon-theme> @ ee3cf47, Vince Liuice; derived from Tela, numix-circle, Papirus and Paper | GPL-3.0 is assumed: the project ships no licence file, the sources it is made from are GPL-3.0 | `~/.local/share/icons/NexusOS*`. Changed: accent colour, folder shadow removed, thin outline on light tiles, two icons clipped to the circle. The recipe of its `install.sh` is written again in `nexus-icons.py` |
| Papirus | <https://github.com/PapirusDevelopmentTeam/papirus-icon-theme> @ 626182c | GPL-3.0 | fallback theme, and the glyph in `nexus-micro.svg` |
| Material Symbols Rounded | <https://github.com/google/material-design-icons> | Apache-2.0 | icon font (downloaded), the folder glyph in `nexus-files-app.svg` |
| Fedora symbol | Font Awesome Free 6.2.1, Fonticons, Inc. | CC BY 4.0 | `assets/icons/fedora-symbolic.svg` |
| Google Sans Flex | Google LLC, Copyright 2015 | OFL-1.1 | `~/.local/share/fonts/illogical-impulse-google-sans-flex/` |
| Silkscreen | Jason Kottke, The Silkscreen Project Authors, <https://github.com/google/fonts> (`ofl/silkscreen`) | OFL-1.1 | `~/.local/share/fonts/silkscreen/` |

## Projects that gave ideas, no code

| Project | Licence | For |
|---|---|---|
| gnome-remote-desktop, <https://github.com/GNOME/gnome-remote-desktop> | GPL-2.0-or-later | `nexus-rdp`: frame control, network measurement, colour range, silence detection, releasing keys, ending dead sessions |
| hypr-rdp, <https://github.com/MuNeNICK/hypr-rdp> | MIT | `nexus-rdp`: taking over a left-over screen, setting its size once |
| wayvnc and neatvnc, <https://github.com/any1/wayvnc>, <https://github.com/any1/neatvnc> | ISC | `nexus-rdp`: frame rate limit; encoder settings that were compared |
| OpenSSH | BSD | `nexus-rdp`: limits before login (`MaxStartups`, `LoginGraceTime`) |
| GNOME Shell (`boxpointer.js`, `background.js`, `unlockDialog.js`, `calendar.js`, `windowManager.js`, `breakManager.js`, `screenshot.js`), mutter, GNOME Settings, gnome-settings-daemon, gdm, gnome-disk-image-mounter, xdg-user-dirs-gtk and other GNOME apps | GPL-2.0-or-later; `background.js` and `unlockDialog.js` read at commit 119761e | crossfades, menus that grow from their button, dialogs on their parent window, minimize animation, calendar, notification and power rules, breaks and bedtime, choosing a screenshot with the keys, many Settings pages |
| KDE Plasma, KWin, KRunner and plasma-nm (`gridlayoutmanager.cpp`, desktop containment) | LGPL-2.0-or-later, GPL | widget positions per screen size, window switcher, squash effect, Wi-Fi QR code |
| gridstack.js, <https://github.com/gridstack/gridstack.js>, and react-grid-layout, <https://github.com/react-grid-layout/react-grid-layout> | MIT | moving desktop widgets on a grid |
| Android Launcher3 | Apache-2.0 | widgets that give way after a pause |
| Rainmeter, <https://github.com/rainmeter/rainmeter> | GPL-2.0 | snapping to screen edges |
| Material Components for Android, <https://github.com/material-components/material-components-android> | Apache-2.0, commit d925edb | limits for spring motion (`Motion.md`) |
| btop, <https://github.com/aristocratos/btop> | Apache-2.0 | boxes with titles in the Terminal style |
| PowerToys, <https://github.com/microsoft/PowerToys> | MIT | paste as plain text, equal snap zones |
| espanso, <https://github.com/espanso/espanso> | GPL-3.0 | named text snippets |
| httm, <https://github.com/kimono-koans/httm> | MPL-2.0 | list of earlier versions of a file |
| hypr-session-restore, <https://github.com/VX1D/hypr-session-restore> and <https://github.com/UpayanChatterjee/hypr-session-restore> | MIT | reopening windows after login |
| hyprland-minimize-plugin, <https://github.com/khalid151/hyprland-minimize-plugin> | none stated | minimizing to a hidden workspace |
| iNiR, <https://github.com/snowarch/iNiR> | GPL-3.0 | notice when the shell uses much memory |
| grimblast, slurp, Waybar, mako, dunst, wlogout, Dash to Dock, udiskie, nautilus-open-any-terminal, Frog (text from pictures), snapper, grub-btrfs | see each project | small behaviours |
| KRdp, Sunshine | see each project | `nexus-rdp`: compared, nothing taken |
| PipeWire, PulseAudio and WirePlumber documentation | see each project | switching to a new headset, names of sound devices |
| Unicode CLDR | Unicode License | short emoji names; `scripts/open/zones.json`: which place belongs to a Windows time zone name (from windowsZones.xml) |
| macOS (with QuickTime and Raycast), Windows 11 (with WinUI guidance), Telegram | observed only | behaviour of Spotlight, Mission Control, snapping, screenshots, widgets, notifications |

Specifications and guides: Material 3, Apple Human Interface Guidelines, GNOME HIG, WAI-ARIA, the freedesktop.org specifications, the Qt 6 documentation, the Google Shell Style Guide,
the ShellCheck wiki, the Quickshell guide, the Arch Wiki.

## Programs that NexusOS uses

They are installed as packages and are not part of this repository. Named here because a feature is built around them: Hyprland, Quickshell (its issues #107 and #919 are why `nexus-qs-watchdog` exists), matugen, materialyoucolor,
grim (MIT), tmux (ISC), GNOME Sushi and nautilus-python (GPL-2.0-or-later), Orca (LGPL-2.1), libqrencode (LGPL-2.1), LocalSend (Apache-2.0), espeak-ng, qalc, GeoClue, xdg-terminal-exec, ffmpegthumbnailer, CUPS (Apache-2.0) and Avahi (LGPL-2.1) for printing.

## Behaviour copied, no code

- How much of a dropped window's title bar stays in reach (`mission/snap/reach.js`): mutter `src/core/constraints.c`, `constrain_titlebar_visible` (GPL-2.0-or-later); the numbers are its own.
- A click on the bar's keyboard button arrives while Spotlight is open: end-4 `GlobalFocusGrab.qml` (GPL-3.0) lets the bar into its grab.
- Messages wait while the screen is shared (`services/ScreenShare.qml`, `Notifications.qml`): KDE Plasma's "Do not disturb while screen sharing"; that PipeWire's nodes tell who shares: DankMaterialShell `PrivacyService.qml` (MIT, Avenge Media LLC); the sign with Stop in the bar: GNOME Shell `js/ui/status/remoteAccess.js` (GPL-2.0-or-later).
- "Couldn't open ..." messages (`~/.local/bin/nexus-do`): GNOME Shell `js/misc/util.js` (GPL-2.0-or-later), which reports a command that could not be started.
- The wheel over a slider on a page scrolls the page (`ScrollUtils.inPage`): Qt Quick Controls' `wheelEnabled` (off by default) and Kirigami's `WheelHandler`, which covers a page's controls while it scrolls.
- Room in the bar (`modules/ii/bar/room/BarRoom.js`): the order of giving way and the room to spare before something comes back are after DankMaterialShell `Modules/DBar/OverflowLayout.js` (MIT, 9d24443); keeping the middle in the middle after GNOME Shell `js/ui/panel.js` (GPL-2.0-or-later).
