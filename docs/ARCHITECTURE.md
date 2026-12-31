# How NexusOS works

## The parts

| Part | Where (in the home folder) | What it does |
|---|---|---|
| Hyprland config | `.config/hypr/` | Windows, keys, gestures, screens, start-up. Written in Lua: `hyprland/` holds the settings, rules and shortcuts, `custom/` the parts with code of their own (tiling, snapping, screens). A shortcut or setting is written in one of them, never in both; your own go in `~/.config/nexusos/my/hyprland.lua` |
| Main shell | `.config/quickshell/nexus/` | Bar, island, dock, dashboard, notifications, lock screen, widgets, Settings. One process: `qs -c nexus` |
| Spotlight | `.config/quickshell/spotlight/` | The launcher. Its own process, so it opens even when the main shell is busy |
| Mission Control | `.config/quickshell/mission/` | Overview, Alt+Tab and the snap overlay. Its own process |
| Hyprland plugins | `src/nexus-hyprplugins/` | `hyprbars` draws title bars, `snapdrag` reports window drags, `xdgminimize` lets GTK apps minimize, `shakecursor` makes the pointer grow when it is shaken |
| Touchpad driver (optional) | `src/nexus-libinput/` | An Arch package of libinput: the pointer starts sooner, and swipes measure the distance of the fingers at every pointer speed. Build it with `makepkg -si`; `sudo pacman -S libinput` goes back. The desktop also works with the standard libinput |
| Theme scripts | `.config/nexusos/theme/`, `.config/matugen/` | Colours for GTK, Qt, the terminal and the icons |
| Helpers | `.local/bin/nexus-*` | Start and watch the shell, updates, reminders, sessions |
| Services | `.config/systemd/user/` | Keep the shell running, mount USB drives, restore reminders |

## Inside the main shell

`shell.qml` loads `panelFamilies/NexusFamily.qml`, which creates each surface when it is needed.

- `services/`: data and system access, no user interface. One source per kind of data, active only while something uses it.
- `modules/common/`: colours and sizes (`Appearance.qml`), settings (`Config.qml`), shared widgets.
- `modules/ii/<surface>/`: one folder per surface. "ii" is the name upstream uses.
- `modules/settings/`: the Settings app. It runs inside the shell process.
- `setups/`: the complete desktops. What several of them use (app list, dock window, player, weather, switches) is in `setups/shared/`.
- `scripts/`: shell and Python helpers that services start.

Spotlight and Mission Control cannot import these files. They read the same settings and colours from disk through their own `Tokens.qml`. The files that all of them need are copies of one source:
`.config/nexusos/shared-qml/sync.sh` lists them and writes the copies, and the tests fail when one differs.

## How the parts talk

- **Keys and scripts to the shell:** Quickshell IPC, for example `qs -c nexus ipc call settings page "Displays"`. `qs -c nexus ipc show` lists every
  target and function. Some keys use Hyprland's global shortcuts (`quickshell:...`) instead, which is faster.
- **Hyprland to the shell:** the event socket. `HyprlandData.qml` decides for each event which data to read again. The `snapdrag` plugin adds its own
  events, which the snap overlay in Mission Control listens to.
- **Shell to Hyprland:** `hyprctl`. Settings that must survive a restart are also written to `custom/settings-ui.lua` and `custom/displays-ui.lua`.
- **System services:** D-Bus or their command-line tools: NetworkManager, BlueZ, UPower, PipeWire, UDisks, polkit.

## Start-up

1. Hyprland reads `hyprland.lua`, which loads `hyprland/`, then `custom/`, then your `~/.config/nexusos/my/hyprland.lua`.
2. `nexus-qs-run` starts the main shell and logs to `~/.cache/nexus/qs-nexus.log`. Spotlight starts some seconds later, when the computer has calmed down.
3. The user services start with the graphical session. `nexus-qs-keeper` and `nexus-qs-watchdog` start a part again if it crashes or hangs.

## Colours

`scripts/colors/switchwall.sh` runs when the wallpaper, the theme or light/dark mode changes:

1. `matugen` makes a palette from the picture or accent and fills the templates in `.config/matugen/templates/`: shell, Hyprland, GTK, fuzzel.
2. `generate_colors_material.py` makes the terminal colours; `applycolor.sh` hands them to the terminals.
3. `nexus-gtk3.py`, `nexus-qt.py` and the other theme scripts update GTK 3 apps, Qt apps and icons.

The shell watches `~/.local/state/quickshell/user/generated/colors.json` and changes without a restart.

## Where settings and data live

| Path | |
|---|---|
| `~/.config/nexusos/config.json` | everything you change in Settings. `Config.qml` holds the defaults |
| `~/.config/nexusos/my/` | your own additions for Hyprland, kitty and fish |
| `~/.config/nexusos/commands/` | your own Spotlight commands; see the README there |
| `~/.config/hypr/custom/settings-ui.lua`, `displays-ui.lua` | written by Settings; do not edit |
| `~/.local/state/quickshell/user/` | to-do list, notes, chats, generated colours |
| `~/.local/state/nexus/good/` | the last good copies of settings, notes, tasks and pins; a damaged file is repaired from them |
| `~/.local/state/nexusos-installer/` | what the installer did, your backed-up files, new versions of files you changed |
| `~/.cache/nexus/` | logs and temporary data |

API keys you enter in the shell are stored in the system keyring, not in these files.

## The installer

`install.sh` (Arch) and `ubuntu/install-ubuntu.sh` do the same steps. What is equal in both is in `lib/both.sh`; the rest differs because of pacman and apt.

1. Copy the files named in `ubuntu/overlay/payload.txt` (Arch: also `packages/files.txt`) from `home/` to a temporary folder. Nothing else is ever installed.
   `packages/repo-only.txt` names what is in `home/` but not installed: developer tools, rules and the remote desktop server.
2. Adapt them to this user and computer: `lib/neutral.py` on Arch, `ubuntu/overlay/ubuntu_overlay.py` on Ubuntu. If a path of another home folder
   is left, the installer stops.
3. `ubuntu/lib/files.py` (used by both) compares them with the home folder, backs up, copies, and writes a list of what it wrote with checksums. That list is how an
   update knows which files you changed, and how uninstall puts everything back.

`back` puts the files of the version before the last update in place again. `doctor` lists what is missing, `lib/report.py` writes the file for a bug report.

## Checks

`tests/checks.sh` runs all quick tests. GitHub runs it for every push and pull request and once a week (`.github/workflows/checks.yml`).

More detail: [ENGINEERING.md](../home/.config/nexusos/ENGINEERING.md) (code conventions) and [DESIGN.md](../home/.config/nexusos/DESIGN.md) (look and motion).
