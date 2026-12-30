# NexusOS on Ubuntu

| Ubuntu | Works | What is different |
|---|---|---|
| 26.04 LTS | yes, with one extra package source | Hyprland 0.57 comes from `ppa:cppiber/hyprland`, Quickshell is compiled on your computer (10 to 30 minutes) |
| 26.10 | yes | Hyprland 0.56: no window title bars, no drag-to-edge snapping, no minimize button in GTK apps |
| 27.04 (in development) | yes | nothing |

For 64-bit PCs (amd64).

The desktop you have stays installed, and you choose between them on the login screen.

## Install

    sudo apt install git
    git clone https://github.com/sa-fw-an/NexusOs.git nexusos
    cd nexusos/ubuntu
    ./install-ubuntu.sh check        # can this computer run it? changes nothing
    ./install-ubuntu.sh --dry-run    # shows what would happen
    ./install-ubuntu.sh

Run it as your normal user, not with sudo; it asks for your password itself. It asks what you want, shows its plan, then asks before it starts. It needs
the internet and about 5 GB of free space (less if you have Ubuntu Desktop). Afterwards restart. On the login screen click your name, then the
gear at the bottom right, and choose **Hyprland** (not the uwsm-managed entry). **SUPER+Enter**
opens a terminal, **SUPER+Space** the search. If something stops the installer, run it again: it goes on where it was.

Keep the `nexusos` folder: updating and uninstalling start from it. The files it copies replace your own with the same names, for example `hyprland.lua`,
`kitty.conf`, `config.fish`, `starship.toml`, GTK and font settings; yours are kept and come back when you uninstall.

**Ubuntu 26.04** comes with a Hyprland that is too old. The installer asks if it may add a PPA with a newer one. A PPA is made by a private
person, not by Ubuntu, and its updates run as root. Only Hyprland and its libraries are allowed from it. It always gives the newest Hyprland, so an
update can break something here until NexusOS is adapted. If you say no, nothing is installed.

**Without questions:** copy `preset.example`, change it, then `./install-ubuntu.sh --yes --preset my-preset`. `--yes` alone never adds the PPA
(`--use-ppa`, or `use_ppa=yes` in the preset) and never enables a login screen (`--login-manager`, or `login_manager=yes`).

**NVIDIA:** install the driver first (`sudo ubuntu-drivers install`) and restart. The installer does not touch drivers.

The installer never touches disks, the boot loader, the kernel, drivers, SSH or network settings. Outside your home folder it adds packages and two rules for
devices (on-screen keyboard, touchpad speed); with your yes also the PPA and the settings of `greetd`.

## Update and repair

    nexus-update                     # system packages, then plugins and Quickshell if they need it (also: Settings, Updates)
    ./install-ubuntu.sh update       # a new version of NexusOS (git pull, then installs it)
    ./install-ubuntu.sh back         # the version before the last update again; files only, no download
    ./install-ubuntu.sh doctor       # lists what is missing or wrong
    ./install-ubuntu.sh report       # writes a file for a bug report, without personal data; read it before you send it

An update that was stopped half way goes on when you run it again. After `back`, log out and in.

After an upgrade to a newer Ubuntu release, run `./install-ubuntu.sh` once more.

On 26.04 use `nexus-update`, not only Ubuntu's own updater: Quickshell must be built again when Qt changes. If the desktop stays empty after an
update, open a terminal with SUPER+Enter and run `nexus-build-quickshell`.

## Make it yours

`~/.config/nexusos/my/` is your folder. No update touches the files you create there:

| File | For |
|---|---|
| `hyprland.lua` | screens, keys, window rules, programs to start; read last, so it wins |
| `kitty.conf` | the terminal |
| `config.fish` | the shell |

What you change in the Settings app is in `~/.config/nexusos/config.json`; updates keep it. You may edit any other file too: an update keeps a file you
changed and puts the new version in `~/.local/state/nexusos-installer/new/`.

## Uninstall

Log out of NexusOS first, and choose another desktop or a text console (Ctrl+Alt+F3). Then:

    ./install-ubuntu.sh uninstall

Puts your old files back, removes what it added to your home folder, its rules for devices and the PPA. Files you changed, and your to-do list, notes and chats, are
moved to `~/nexusos-removed-DATE`. `~/.config/nexusos/my` keeps your files. Installed packages stay; it prints the commands to remove them, and which ones came from the PPA.

## Not included on Ubuntu

- Music recognition, video wallpapers, AUR packages.
- The Recovery page of Settings: its steps are for the Arch disk layout.
- "Previous versions" in Files shows up only with btrfs and snapper, when you may read the snapshots.
- The Wi-Fi and network panels need NetworkManager (standard on Ubuntu Desktop, not on Server).
- If you turned the firewall on, LocalSend needs port 53317 open. The installer does not change the firewall.

The full list is in `packages/MAPPING.md`.

## For maintainers

The files come from `../home`, the same ones the Arch version uses; nothing is stored twice. `make-tree.sh` builds `tree/` from them (the installer does
this itself): `overlay/payload.txt` says what is copied, `overlay/ubuntu_overlay.py` changes it for Ubuntu. What is right on Arch too belongs in `home/`.
Run `./make-tree.sh` before you commit a change in `home/`: it stops when an edit no longer fits, and then the installer would stop too.
Tests: `tests/files-test.py` (copying, updating, stopping halfway, going back; takes ten seconds), `tests/run-containers.sh` (needs docker; one container at a time, 3 GB), `tests/arch-parity.sh OLD_HOME NEW_HOME`.

## Credits

The list of packages for building Quickshell on Ubuntu 26.04, and using this PPA there, come from
[LinuxBeginnings/Ubuntu-Hyprland](https://github.com/LinuxBeginnings/Ubuntu-Hyprland) (GPL-3.0), the successor of JaKooLit's installers. So do the ideas of
a preset file, a list of choices, a final check and the NVIDIA notice. PPA: [cpiber/hyprland-ppa](https://github.com/cpiber/hyprland-ppa).
