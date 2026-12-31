# Installing NexusOS

This guide goes from a running Arch Linux to the first login. For Ubuntu, do steps 1 and 2 and then read [ubuntu/README.md](../ubuntu/README.md):
the commands are the same, the questions are different.

NexusOS does not install an operating system. You need a working Arch Linux with a normal user, `sudo` and a network connection. A desktop is not needed.

## 1. Get the files

    sudo pacman -Syu --needed git
    git clone --depth 1 https://github.com/sa-fw-an/NexusOs.git nexusos
    cd nexusos

Keep the folder: updating and uninstalling start from it.

**Wallpapers.** The installer gets one for each desktop setup. All others are in [nexusos-wallpapers](https://github.com/sa-fw-an/nexusos-wallpapers):
choose them in Settings › Wallpaper › Get more, which downloads only the ones you pick.

## 2. Look before you install

    ./install.sh check
    ./install.sh --dry-run

`check` says if this computer can run it. `--dry-run` lists the packages, downloads and files. Neither changes anything.

## 3. Install

    ./install.sh

It asks what you want:

| Choice | Default | |
|---|---|---|
| `plugins` | yes | window title bars, drag-to-edge snapping, minimize button in GTK apps; compiled here in a few minutes |
| `bluetooth` | yes | the Bluetooth programs; it does not turn Bluetooth on |
| `extra_apps` | yes | GNOME apps (text editor, calculator, clocks, calendar, scanner, disks and more), picture, document and video viewer, file previews, screen reader |
| `cjk_fonts` | yes | Chinese, Japanese and Korean fonts |
| `gtk_look` | yes | theme, icons and font for GTK apps; changes them in GNOME too |
| `wallpapers` | yes | one wallpaper for each desktop setup, in `~/Pictures/Wallpapers/nexusos` |

If you have no login screen, it offers `greetd`, a small text login screen; the default is no. Then it shows a plan and asks before it starts:

1. **Packages.** It runs `sudo pacman -Syu` with the missing packages, so your whole system is updated: Arch does not support adding packages to an
   outdated system. On a small installation this is about 1 GB to download. All packages are from the official repositories; nothing comes from the AUR.
2. **Files.** It copies the desktop into your home folder. A file of yours that is in the way is saved in `~/.local/state/nexusos-installer/backup/` first.
3. **Downloads.** Four fonts and a cursor theme from GitHub and one Python package from PyPI, each checked against a fixed checksum.
4. **Outside your home folder** it adds only two rules for devices, for the on-screen keyboard and the speed of the touchpad (`/etc/udev/rules.d/7?-nexusos-*.rules`, `/usr/local/lib/nexusos`), and with `greetd` its settings. Uninstalling takes them out.
5. **Plugins and colours.** It compiles the Hyprland plugins and makes the first colours from the wallpaper.

At the end it lists what is missing, or says that nothing is.

**Without questions:** `./install.sh --yes`. To change the defaults (after the first install: your last choices), write a file with lines like `bluetooth=no` or `wallpapers=no` and add `--preset FILE`.
`--yes` alone never enables a login screen; `--login-manager` does.

## 4. First login

Restart the computer: the system update often brings a new kernel. On the login screen choose **Hyprland**, not the entry with "uwsm". Without a login screen, log in on a text console and run:

    start-hyprland

The first start takes some seconds longer. A welcome window opens. Good first steps:

- **Super+/** shows all shortcuts, **Super+I** opens Settings.
- Settings › Displays: arrangement and scale. Settings › Wallpaper: picture and colours.
- Bluetooth off? `sudo systemctl enable --now bluetooth`
- The [user guide](../home/.config/nexusos/GUIDE.md) explains the rest. It is also on your computer: `~/.config/nexusos/GUIDE.md`.

## Your own settings

What you change in Settings is kept in `~/.config/nexusos/config.json`. For everything else there is `~/.config/nexusos/my/`, which no update touches:

| File | |
|---|---|
| `hyprland.lua` | screens, keys, window rules, programs to start; read last, so it wins |
| `kitty.conf` | the terminal |
| `config.fish` | the fish shell |

## Update

    ./install.sh update

This gets the new version with `git pull` and installs it with your earlier choices. A file you changed is kept; the new version of it is put in
`~/.local/state/nexusos-installer/new/`, so you can compare them. System packages: `nexus-update`, or Settings › Updates.

Stopped half way (power, full disk, Ctrl+C)? Run the same command again: it goes on where it stopped and your own files stay safe.

## Back to the version before

    ./install.sh back --dry-run    # shows what would happen
    ./install.sh back

An update keeps the files of the version it replaces. `back` puts them in place again, without a download, also from a text console (Ctrl+Alt+F3).
Files you changed stay as they are. Log out and in afterwards. `back` once more brings the newer version again, and so does the next update.
It covers the desktop, not the system packages: for those, see the packages in `/var/cache/pacman/pkg`, or your snapshots.

## Uninstall

    ./install.sh uninstall --dry-run    # shows what would happen
    ./install.sh uninstall

Log out first and do this from another desktop or a text console: it stops if NexusOS is running. Your old files come back. Files you changed, notes, the to-do list and chats move to
`~/nexusos-removed-DATE`. Files you made in `~/.config/nexusos/my/` stay.

## Optional programs

NexusOS uses these if they are there. The first three are only in the [AUR](https://wiki.archlinux.org/title/Arch_User_Repository). You install them yourself:

| Package | For |
|---|---|
| `localsend-bin` | sending files to a nearby phone or computer |
| `mpvpaper` | video wallpapers |
| `wlogout` | the power menu if the shell itself is not running |
| `fprintd` | unlocking with a fingerprint, if your computer has a sensor that it supports |
| `python-google-auth`, `python-requests` | translating the screen with Super+Shift+T, which needs a Google Cloud key of your own |

The remote desktop server in `home/src/nexus-rdp` is not installed either.

## When something goes wrong

Start with:

    ./install.sh doctor

It lists missing parts, a damaged list of files, an update that stopped half way, settings that cannot be read, folders you may not write to and a full disk.

**Reporting a problem:** `./install.sh report` writes one file with the versions, the hardware, the doctor's result and the last errors, and says where it is.
It leaves out names, network names, paths in your home folder and keys. It sends nothing. Read it before you attach it to a report.

| Problem | What to do |
|---|---|
| "is a symbolic link (a dotfiles repository?)" | A folder like `~/.config/hypr` is a link. The installer does not write through it. Move the link away, then try again |
| pacman reports a conflict | It names the two packages. With `--yes` it stops there; run `./install.sh` without `--yes` and pacman asks which one to keep |
| A download fails | Run the installer again. It continues where it stopped |
| A plugin did not build | The desktop works without it. The log is in `~/.cache/nexusos-installer/`. After a system update, restart the computer and run the installer again |
| Black screen, only a cursor | Press Super+Return for a terminal and read `~/.cache/nexus/qs-nexus.log`. Ctrl+Super+R restarts the shell |
| No window title bars after an update | `FORCE_PLUGINS=1 nexus-update`, then log out and in |
| The desktop is broken after `./install.sh update` | `./install.sh back`, then log out and in |
| "You may not write in ..." | A folder in your home belongs to root, mostly after a program was started with `sudo`. The message has the command that makes it yours |
| "The installer is already running" | It is open in another window, or waits there for your answer |
| "The disk is too full" | Nothing was changed. Make room (`sudo pacman -Sc` empties the package cache), then run it again |
| A file ends in `.broken-DATE` | It was damaged and the last good copy took its place. Older copies are in `~/.local/state/nexus/good` |
| Wrong or no colours | Settings › Wallpaper: choose a picture again. After a new Python version, run the installer again |
| "The login keyring did not get unlocked" after logging in | You log in on a text console or a login screen that does not open the password store. Type your password, or see [GNOME/Keyring](https://wiki.archlinux.org/title/GNOME/Keyring#PAM_step) in the Arch wiki. The login screen that the installer sets up does it |
| No web browser | None is installed for you. For example: `sudo pacman -S firefox` |
| The Wi-Fi page is empty | It needs NetworkManager. The installer does not change your network setup |
| You want your old desktop back | Choose it on the login screen; it is still installed. `./install.sh uninstall` removes NexusOS |
