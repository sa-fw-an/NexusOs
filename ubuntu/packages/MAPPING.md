# Arch packages and their Ubuntu names

What the installer installs is in `ubuntu.txt`. Only names that differ are listed here; the others are the same (hyprlock, kitty, btop, grim, jq ...).

| Arch | Ubuntu |
|---|---|
| hyprland | hyprland; 26.04: from ppa:cppiber/hyprland |
| quickshell | quickshell; 26.04: built from the pinned source |
| hyprland headers (in the same package) | hyprland-dev and the -dev packages in `[plugins]`; 26.04: in the PPA's hyprland |
| hyprpolkitagent | not needed, the shell has its own password dialog |
| qt6-5compat, qt6-multimedia, qt6-positioning ... | qml6-module-qt5compat-graphicaleffects, qml6-module-qtmultimedia, qml6-module-qtpositioning ... |
| qt6-imageformats, qt6-svg | qt6-image-formats-plugins, qt6-svg-plugins |
| kirigami, syntax-highlighting | qml6-module-org-kde-kirigami, qml6-module-org-kde-syntaxhighlighting |
| pipewire, pipewire-pulse, pipewire-alsa | pipewire-audio, pipewire-pulse, pipewire-bin |
| libpulse | pulseaudio-utils |
| glib2, libnotify, libsecret | libglib2.0-bin, libnotify-bin, libsecret-tools |
| libqalculate | qalc |
| tesseract, tesseract-data-eng | tesseract-ocr, tesseract-ocr-eng |
| python-opencv, python-pillow, python-numpy | python3-opencv, python3-pil, python3-numpy |
| gvfs-mtp | gvfs-backends |
| geoclue | geoclue-2.0 and geoclue-2-demo (the weather place lookup; its helper programs are in /usr/libexec) |
| loupe, papers | the same names, optional ("more apps") |
| sushi | gnome-sushi |
| nautilus-python | python3-nautilus (its gir1.2-nautilus-4.1 comes with it) |
| gtk3 (gtk-launch) | libgtk-3-bin |
| localsend-bin | the official .deb, unpacked into ~/.local/share/nexusos/localsend without root |
| noto-fonts, noto-fonts-cjk, noto-fonts-emoji | fonts-noto-core, fonts-noto-cjk, fonts-noto-color-emoji |
| bluez, bluez-utils | bluez |
| pacman-contrib (checkupdates), yay | apt, through `nexus-pkg`; there is no AUR part |

## Not in Ubuntu, downloaded by the installer (version and sha256 in `downloads.tsv` and `python.txt`)

matugen, LocalSend, adw-gtk3, JetBrains Mono Nerd Font, Material Symbols, Readex Pro, Space Grotesk, materialyoucolor (Python).

## Not in Ubuntu and left out

| Missing | What does not work |
|---|---|
| hyprshot | nothing the shell needs: screenshots use grim and slurp |
| songrec | recognising music |
| translate-shell | translating in the sidebar and of selected screen text |
| mpvpaper | video wallpapers |
| mission-center | the task manager button opens btop |
| darkly, kde-material-you-colors, breeze-plus | KDE apps use the Breeze style with NexusOS colours, breeze icons |
| Settings > Recovery | its steps are for the Arch laptop's btrfs layout and start menu. "Previous versions" in Files shows only where snapper keeps snapshots you may read |
| coredumpctl (systemd-coredump) | when the shell freezes and is restarted, the saved evidence has no thread stacks; Ubuntu uses apport instead |

## Left out on purpose

Laptop-specific parts of the Arch version: fingerprint driver, Intel graphics settings, remote desktop server, server mode, kernel copy on
the EFI partition, boot splash, snapshots (snapper, grub-btrfs). Also Docker, editors, browsers and other personal programs.
