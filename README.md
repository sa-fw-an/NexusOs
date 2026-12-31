# NexusOS

A complete desktop for [Hyprland](https://hypr.land) on Arch Linux and Ubuntu. NexusOS is not a distribution: it is a set of configuration files,
a shell written in QML for [Quickshell](https://quickshell.org), and an installer that puts them in your home folder and can take them out again.

![The desktop, light](docs/pictures/desktop-light.webp)

<details>
<summary>More pictures</summary>

| Light | Dark |
|---|---|
| ![Dashboard, light](docs/pictures/dashboard-light.webp) | ![Dashboard, dark](docs/pictures/dashboard-dark.webp) |
| ![Search, light](docs/pictures/launcher-light.webp) | ![Search, dark](docs/pictures/launcher-dark.webp) |
| ![Window overview, light](docs/pictures/overview-light.webp) | ![Window overview, dark](docs/pictures/overview-dark.webp) |
| ![Settings, light](docs/pictures/settings-light.webp) | ![Settings, dark](docs/pictures/settings-dark.webp) |
| ![Desktop, light](docs/pictures/desktop-light.webp) | ![Desktop, dark](docs/pictures/desktop-dark.webp) |

</details>

## What it includes

- Nine complete desktop setups to switch between: the standard one and eight others, each with its own bar, widgets, lock screen and wallpaper; mix your own from their parts, and share it as a file
- Your calendars in the dashboard, the clock and the widgets (Google, Outlook, iCloud and others, by link), and screen time with reminders for breaks and bedtime, kept on your computer only
- Bar with a dynamic island, dock, dashboard, notifications, lock screen, session menu and on-screen keyboard
- Spotlight: apps, files, open windows, clipboard history, emoji, calculator and your own commands
- Mission Control, Alt+Tab, snap layouts and window title bars (small Hyprland plugins)
- Works with the keyboard alone, with high contrast, larger text and reduced motion
- Touchpad gestures that follow the fingers: four up for Mission Control, four down for the desktop, sideways to change desktops
- A pointer that grows when you shake it
- Floating or tiled windows, switched with one key; four tiling styles
- A guide book with a search box for every feature and shortcut
- A Settings app for displays, sound, Wi-Fi, Bluetooth, printers, power, touchpad gestures, shortcuts, theme and accessibility
- Colours from the wallpaper or from a preset, in the shell and in GTK, Qt and terminal apps, light and dark
- GNOME's apps for the everyday things: files, text, films, pictures, documents, calculator, clocks, calendar, scanner, disks
- Desktop widgets, screenshots, screen recording and text recognition

## Requirements

- A 64-bit PC (x86_64) with Arch Linux, or Ubuntu 26.04, 26.10 or 27.04
- A normal user with `sudo`, and an internet connection
- About 5 GB of free disk space on a small Arch installation, less if you already have a desktop
- Hyprland 0.57 and Quickshell 0.3 on Arch; the installer gets them
- NetworkManager, if you want the Wi-Fi and network panels

## Install

```
git clone --depth 1 https://github.com/sa-fw-an/NexusOs.git nexusos
cd nexusos
./install.sh check        # can this computer run it? changes nothing
./install.sh --dry-run    # shows what would happen
./install.sh
```

The same commands work on Arch and on Ubuntu. On Arch, missing packages are installed with `pacman -Syu`, so the whole system is updated too.
Then restart the computer, and choose **Hyprland** on the login screen. [docs/INSTALL.md](docs/INSTALL.md) has every step, and what to do when something fails.

The installer never touches disks, the boot loader, the kernel, drivers, SSH or network settings. It backs up every file it replaces.

## Daily use

| Keys | |
|---|---|
| Super+Space | Spotlight |
| Super+Tab | Mission Control |
| Super+Return | Terminal |
| Super+A | Dashboard |
| Super+O | Chat with your own AI agent (once you set one up) |
| Super+I | Settings |
| Super+Shift+W | Switch the desktop setup |
| Super+/ | All shortcuts |
| Super+H | Guide book |
| Super+Y | Switch between floating and tiled windows |

The full guide is [GUIDE.md](home/.config/nexusos/GUIDE.md). Your own additions go in `~/.config/nexusos/my/`; updates never change files there.

## Update

```
nexus-update              # system packages, and the Hyprland plugins when Hyprland changed
./install.sh update       # a new version of NexusOS, in the folder you cloned
./install.sh back         # the version before that update, without a download
```

An update keeps every file you changed and puts the new version next to it in `~/.local/state/nexusos-installer/new/`.

## Uninstall

```
./install.sh uninstall --dry-run
./install.sh uninstall
```

This puts your old files back. What you made meanwhile (changed files, notes, to-do list) moves to `~/nexusos-removed-DATE`. Packages stay; it prints
the command to remove the ones it added.

## Help

`./install.sh doctor` lists what is missing. `./install.sh report` writes a file for a [bug report](https://github.com/sa-fw-an/NexusOs/issues/new/choose),
without personal data. Security problems: [a private report](.github/SECURITY.md).

## Guides

- [Installing](docs/INSTALL.md), and [on Ubuntu](ubuntu/README.md)
- [Using it](home/.config/nexusos/GUIDE.md)
- [How it works](docs/ARCHITECTURE.md) and [changing it](docs/DEVELOPMENT.md)
- [Changes](CHANGELOG.md)

## Credits

The shell started as a fork of [end-4/dots-hyprland](https://github.com/end-4/dots-hyprland) and takes parts from
[Caelestia](https://github.com/caelestia-dots/shell), [DankMaterialShell](https://github.com/AvengeMedia/DankMaterialShell),
[Omarchy](https://github.com/basecamp/omarchy) and [Noctalia](https://github.com/noctalia-dev/noctalia-shell). The desktop setups are based on
[iNiR](https://github.com/snowarch/iNiR) by snowarch, [end4-pC](https://github.com/pctrade/end4-pC), [impasto](https://github.com/andreumassanet/impasto),
Caelestia and [caelestia-desktop-hud](https://github.com/atheon006/caelestia-desktop-hud). The icons are Vince Liuice's
[Tela circle](https://github.com/vinceliuice/Tela-circle-icon-theme). [CREDITS.md](home/.config/nexusos/CREDITS.md) lists what was taken from where.

## Licence

The code is under the GNU General Public License, version 3 only: [LICENSE](LICENSE). Parts from other projects:
[THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md). Wallpapers and their sources: [nexusos-wallpapers](https://github.com/sa-fw-an/nexusos-wallpapers).
