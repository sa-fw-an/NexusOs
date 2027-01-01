# Arch packages and their Ubuntu names

What the installer installs is in `ubuntu.txt`. Only names that differ are listed here; the others are the same (hyprlock, kitty, btop, grim, jq ...).

| Arch | Ubuntu |
|---|---|
| hyprland | hyprland; 26.04: from ppa:cppiber/hyprland |
| quickshell | quickshell; 26.04: built from the pinned source |
| hyprland headers (in the same package) | hyprland-dev and the -dev packages in `[plugins]`; 26.04: in the PPA's hyprland |
| qt6-imageformats, qt6-svg, kimageformats | qt6-image-formats-plugins, qt6-svg-plugins, kimageformat6-plugins |
| kirigami, syntax-highlighting | qml6-module-org-kde-kirigami, qml6-module-org-kde-syntaxhighlighting |
| pipewire, pipewire-pulse, pipewire-alsa | pipewire-audio, pipewire-pulse, pipewire-bin |
| libpulse | pulseaudio-utils |
| glib2, libnotify, libsecret | libglib2.0-bin, libnotify-bin, libsecret-tools |
| libqalculate | qalc |
| tesseract, tesseract-data-eng | tesseract-ocr, tesseract-ocr-eng |
| zbar | zbar-tools |
| python-opencv, python-pillow, python-numpy | python3-opencv, python3-pil, python3-numpy |
| gvfs-mtp | gvfs-backends |
| appstream, archlinux-appstream-data | appstream, gir1.2-appstream-1.0, apt-config-icons (the pictures come with the next `apt update`) |
| geoclue | geoclue-2.0 and geoclue-2-demo (the weather place lookup; its helper programs are in /usr/libexec) |
| gst-libav, gst-plugins-ugly, gst-plugin-va, gst-plugin-dav1d | gstreamer1.0-libav, gstreamer1.0-plugins-ugly, gstreamer1.0-plugins-bad |
| colord | colord-data |
| wl-clip-persist | not in Ubuntu: a copy is gone when its app closes, the history still has it |
| loupe, papers | the same names, optional ("more apps") |
| sushi | gnome-sushi |
| nautilus-python | python3-nautilus (its gir1.2-nautilus-4.1 comes with it) |
| gtk3 (gtk-launch) | libgtk-3-bin |
| localsend-bin | the official .deb, unpacked into ~/.local/share/nexusos/localsend without root |
| glibc-locales | locales-all |
| noto-fonts, noto-fonts-cjk, noto-fonts-emoji | fonts-noto-core, fonts-noto-cjk, fonts-noto-color-emoji |
| bluez, bluez-utils | bluez |
| pacman-contrib (checkupdates), yay | apt, through `nexus-pkg`; there is no AUR part |

## Not in Ubuntu, downloaded by the installer (version and sha256 in `downloads.tsv` and `python.txt`)

matugen, LocalSend, adw-gtk3, JetBrains Mono Nerd Font, Material Symbols, Readex Pro, Rubik, Space Grotesk, materialyoucolor (Python).

## Not in Ubuntu and left out

| Missing | What does not work |
|---|---|
| hyprshot | nothing the shell needs: screenshots use grim and slurp |
| songrec | recognising music |
| mpvpaper | video wallpapers |
| pika-backup | the backup program |
| mission-center | the task manager button opens btop |
| Settings > Recovery | its steps are for one btrfs layout and start menu on Arch. "Previous versions" in Files shows only where snapper keeps snapshots you may read |
| coredumpctl (systemd-coredump) | when the shell freezes and is restarted, the saved evidence has no thread stacks; Ubuntu uses apport instead |

## Left out on purpose

Parts of the Arch version for particular hardware or uses: fingerprint driver, Intel graphics settings, remote desktop server, server mode, kernel copy on
the EFI partition, boot splash, snapshots (snapper, grub-btrfs). Also Docker, editors, browsers and other personal programs.
