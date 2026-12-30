#!/bin/bash
# NexusOS for Ubuntu 26.04 LTS, 26.10 and 27.04.
#   ./install-ubuntu.sh [install] [options]    install, or update after getting a new version of this folder
#   ./install-ubuntu.sh update [options]       get the new version (git pull, if this folder is a git clone) and install it
#   ./install-ubuntu.sh check                  can this computer run it? changes nothing
#   ./install-ubuntu.sh back [--dry-run]       the version before the last update again (files only, no packages)
#   ./install-ubuntu.sh doctor                 after installing: lists what is missing or wrong
#   ./install-ubuntu.sh report                 write a file for a bug report, without personal data
#   ./install-ubuntu.sh uninstall [--dry-run]  put your old files back
# Options:
#   --dry-run         only show what would happen
#   --yes             no questions: the default choices (or your last ones)
#   --preset FILE     take the choices from FILE (see preset.example), for unattended installs together with --yes
#   --use-ppa         Ubuntu 26.04 only: allow the package source ppa:cppiber/hyprland (not made by Ubuntu)
#   --login-manager   install greetd, a small login screen, if there is none
# --yes alone never adds a package source and never enables a login manager.
# Never touched: disks, boot loader, kernel, drivers, SSH, network settings. Package sources: only with your yes to the PPA.
set -euo pipefail
D=$(dirname "$(readlink -f "$0")")
export PATH="/usr/bin:$PATH"          # the Python and compiler of the system, not those of conda, pyenv or Homebrew
[ -n "${HOME:-}" ] && [ -d "$HOME" ] || { printf '\nStopped: HOME is not set.\n' >&2; exit 1; }
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/nexusos-installer"
VENV="$HOME/.local/state/quickshell/.venv"
DL="${XDG_CACHE_HOME:-$HOME/.cache}/nexusos-installer"
FONTS="$HOME/.local/share/fonts/nexusos"
QS="$HOME/.local/share/nexusos/quickshell"
PPA_LIST=/etc/apt/sources.list.d/nexusos-hyprland-ppa.sources
PPA_KEY=/etc/apt/keyrings/nexusos-hyprland-ppa.asc
COLLECTION="${NEXUS_COLLECTION:-https://raw.githubusercontent.com/sa-fw-an/nexusos-wallpapers/main}"
PPA_PIN=/etc/apt/preferences.d/nexusos-hyprland-ppa
SUPPORTED="NexusOS supports Ubuntu 26.04 LTS, 26.10 and 27.04 on 64-bit PCs (amd64) only. Nothing was changed."
dry=0 yes=0 action=install preset="" ppa_new=0 before="" work="" t=""
# stopped (error, "no", Ctrl-C) after adding the PPA but before installing from it: take it out again
trap '[ -z "$work" ] || rm -rf "$work"; [ -z "$t" ] || rm -rf "$t"; [ $ppa_new = 0 ] || undo_ppa; [ -z "$before" ] || rm -f "$before"' EXIT
trap 'exit 130' INT TERM

# the choices: name, default, text
CHOICES=(plugins bluetooth extra_apps cjk_fonts gtk_look wallpapers)
declare -A C=([plugins]=yes [bluetooth]=yes [extra_apps]=yes [cjk_fonts]=yes [gtk_look]=yes [wallpapers]=yes [use_ppa]=no [login_manager]=no)
declare -A TXT=(
    [plugins]="Window title bars and drag-to-edge snapping (compiled here, needs developer packages)"
    [bluetooth]="Bluetooth"
    [extra_apps]="More apps: text editor, video player, file previews, LocalSend, screen reader"
    [cjk_fonts]="Chinese, Japanese and Korean fonts"
    [gtk_look]="Use the NexusOS theme, icons and font in GTK apps (changes GNOME too)"
    [wallpapers]="A wallpaper for each desktop setup (more later in Settings > Wallpaper > Get more)")

say()  { printf '\n==> %s\n' "$*"; }
die()  { printf '\nStopped: %s\n' "$*" >&2; exit 1; }
run()  { if [ $dry = 1 ]; then printf '  would run: %s\n' "$*"; else "$@"; fi; }
ask()  { local r; [ -t 0 ] || return 1; read -rp "$1 [y/N] " r; [[ $r =~ ^[Yy] ]]; }
read_choices() { # FILE [own]: lines "name=yes" or "name=no"; read as text, never executed. own: our notes, see ../lib/install.sh
    local l k v
    while IFS= read -r l || [ -n "$l" ]; do
        l=${l%%#*}; l=${l//[[:space:]]/}; [ -n "$l" ] || continue
        k=${l%%=*} v=${l#*=}
        if [ "${2:-}" = own ]; then [ -n "$k" ] && [ -n "${C[$k]:-}" ] && [[ $v =~ ^(yes|no)$ ]] || continue; fi
        [ -n "$k" ] && [ -n "${C[$k]:-}" ] && [[ $v =~ ^(yes|no)$ ]] || die "$1: '$l' is not a known choice (name=yes or name=no; see preset.example)."
        C[$k]=$v
    done < "$1"
}

while [ $# -gt 0 ]; do case "$1" in
    --dry-run) dry=1 ;; --yes|-y) yes=1 ;; --use-ppa) o_ppa=1 ;; --login-manager) o_lm=1 ;;
    --preset) [ -f "${2:-}" ] || die "--preset needs a file."; preset=$2; shift ;;
    install|update|back|check|doctor|report|uninstall) action=$1 ;;
    -h|--help) sed -n '2,/^set -/{/^set -/d;s/^# \{0,1\}//;p}' "$0"; exit 0 ;;
    *) echo "unknown option: $1 (see --help)" >&2; exit 64 ;;
esac; shift; done
dryflag=(); [ $dry = 1 ] && dryflag=(--dry-run)

os() { ( . /etc/os-release; eval "echo \"\${$1:-}\"" ); }
candidate() { LC_ALL=C apt-cache policy "$1" 2>/dev/null | sed -n 's/^  Candidate: //p' | grep -vx '(none)' || true; }
at_least() { [ -n "$1" ] && dpkg --compare-versions "$1" ge "$2"; }
installed() { [ "$(dpkg-query -W -f '${db:Status-Status}' "$1" 2>/dev/null)" = installed ]; }
version() { installed "$1" && dpkg-query -W -f '${Version}' "$1"; }
save_choices() { local k; for k in "${CHOICES[@]}"; do echo "$k=${C[$k]}"; done > "$STATE/choices"; }
mkstate() { # the folder for this installer's notes; remembers which parent folders were not there, for uninstall
    local d=$STATE l=(); [ ! -d "$STATE" ] || return 0
    while [ ! -e "$d" ]; do l+=("$d"); d=$(dirname "$d"); done; mkdir -p "$STATE"; printf '%s\n' "${l[@]}" >> "$STATE/dirs"
}

# ------------------------------------------------------------------ which system is this?
if [ "$action" != uninstall ]; then
    release=$(os VERSION_ID)
    [ "$(os ID)" = ubuntu ] && [[ $release =~ ^(26\.04|26\.10|27\.04)$ ]] && [ "$(dpkg --print-architecture 2>/dev/null)" = amd64 ] || die "$SUPPORTED"
fi
[ "$(id -u)" != 0 ] || die "run this as your normal user; it asks for sudo when it needs it."

# ------------------------------------------------------------------ the Hyprland PPA (26.04 only)
add_ppa() {
    # the key is in this folder (fingerprint A54D 23B6 2FF3 FCC7 6EFF 71E8 FDBA AA1C F0CC F48E, as on the PPA's Launchpad page)
    sudo install -Dm644 "$D/packages/ppa-cppiber-hyprland.asc" "$PPA_KEY"
    printf 'Types: deb\nURIs: https://ppa.launchpadcontent.net/cppiber/hyprland/ubuntu\nSuites: %s\nComponents: main\nArchitectures: amd64\nSigned-By: %s\n' \
        "$(os VERSION_CODENAME)" "$PPA_KEY" | (umask 022; sudo tee "$PPA_LIST" >/dev/null)      # apt also reads it as you
    ppa_pin | (umask 022; sudo tee "$PPA_PIN" >/dev/null)
}
ppa_pin() { cat <<'P'
# Written by the NexusOS installer: from this PPA only Hyprland and what it needs, nothing else.
Package: hyprland hyprland-data hyprlock hypridle hyprpicker hyprsunset hyprland-guiutils xdg-desktop-portal-hyprland libhypr* libaquamarine* libudis86* libxcb-errors* libsdbus-c++* wayland-protocols
Pin: release o=LP-PPA-cppiber-hyprland
Pin-Priority: 500

Package: *
Pin: release o=LP-PPA-cppiber-hyprland
Pin-Priority: -1
P
}
remove_ppa() { sudo rm -f "$PPA_LIST" "$PPA_KEY" "$PPA_PIN" || return 1; sudo apt-get update -qq || true; }
undo_ppa() {
    if [ -n "$(from_ppa)" ]; then echo "The PPA stays, because some packages from it are already installed. Run the installer again to finish."
        [ ! -e "$before" ] || { mkstate; mv "$before" "$STATE/installed-before-ppa"; }
    else echo "Taking the PPA out again."; remove_ppa || echo "That was refused. An administrator can do it with: sudo rm -f $PPA_LIST $PPA_KEY $PPA_PIN"; rm -f "$before"; fi
}
one_only() { # see ../lib/install.sh
    exec 9< "$HOME"; flock -w 5 -E 75 9 || [ $? != 75 ] || die "the installer is already running, maybe in another window. Nothing was changed."
}
need_sudo() { # once, before the first change: a wrong password must not stop the work halfway
    command -v sudo >/dev/null || die "sudo is not installed. Nothing was changed."
    sudo -v || die "sudo did not accept you: only an administrator of this computer can install packages. Nothing was changed."
}
from_ppa() { # installed packages whose installed version is the PPA's: "name version"
    local -x LC_ALL=C      # one sort order for sort and comm: in other languages Ubuntu's comm refuses what sort made, and packages are missed
    local f; f=$(apt-get indextargets --format '$(FILENAME)' 'Created-By: Packages' 2>/dev/null | grep 'cppiber_hyprland' | head -1)
    [ -n "$f" ] || return 0
    /usr/lib/apt/apt-helper cat-file "$f" | awk '/^Package:/{p=$2} /^Version:/{print p, $2}' | sort -u \
        | comm -12 - <(dpkg-query -W -f '${binary:Package} ${Version}\n' | sed 's/:amd64 / /' | sort -u)
}

case "$action" in install|update|back|uninstall) [ $dry = 1 ] || one_only ;; esac

# ------------------------------------------------------------------ uninstall
if [ "$action" = uninstall ]; then
    [ -d "$STATE" ] || die "NexusOS is not installed here ($STATE is missing)."
    [ $dry = 1 ] || { [ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && ! pgrep -u "$(id -u)" -x Hyprland >/dev/null 2>&1; } || die "you are using NexusOS now, or it still runs on another screen (Ctrl+Alt+F1 to F7), and it would write its files again. Log out, choose another desktop or a text console (Ctrl+Alt+F3), and run this there."
    # a damaged list of files stops it: known before anything is taken out
    python3 -I "$D/lib/files.py" uninstall "$HOME" "$STATE" --dry-run >/dev/null || exit 1
    say "Removing NexusOS files and restoring yours"
    left=(); root() { run sudo "$@" || left+=("sudo $*"); }      # refused: goes on with your files, and says at the end what is left
    [ ! -x "$HOME/.local/bin/nexus-keep" ] || run "$HOME/.local/bin/nexus-keep" --off 9<&- || true     # its lines in ~/.profile
    run systemctl --user stop nexus-qs-watchdog.service nexus-qs-keeper.service nexus-drive-automount.service nexus-qs-logclean.timer 2>/dev/null || true
    run systemctl --user disable --now nexus-icons.path nexus-app-bars.path nexus-app-bars.service 2>/dev/null || true
    [ ! -x "$HOME/.local/bin/nexus-app-bars" ] || run "$HOME/.local/bin/nexus-app-bars" --undo 9<&- || true     # the title bar switches of your apps
    if [ -s "$STATE/gsettings" ]; then while IFS=$'\t' read -r k v; do
        s=org.gnome.desktop.interface; [ "$k" = "${k#*/}" ] || s=${k%/*}
        if [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then run gsettings set "$s" "${k#*/}" "$v" || true
        else echo "  no desktop session here; to put this setting back, run in one: gsettings set $s ${k#*/} \"$v\""; fi
    done < "$STATE/gsettings"; fi
    if [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] && [ "$(gsettings get org.gnome.desktop.wm.preferences button-layout 2>/dev/null)" = "':minimize,maximize,close'" ]; then run gsettings reset org.gnome.desktop.wm.preferences button-layout || true; fi
    moved=0; NEXUS_SAVED="$HOME/nexusos-removed-$(date +%Y%m%d-%H%M%S)"; export NEXUS_SAVED
    if [ -s "$STATE/downloads" ]; then while read -r f; do case "$f" in
        "$HOME"/Pictures/*) # a picture of yours with the same name is not taken out
            if [ ! -f "$f" ] || [ "$f" != "${f%.part}" ] || sha256sum "$f" | grep -qxFf - "$STATE/made" 2>/dev/null; then run rm -rf -- "$f"
            elif [ $dry = 1 ]; then echo "  would move ~/${f#"$HOME"/} to $NEXUS_SAVED"
            else mkdir -p "$NEXUS_SAVED/Pictures"; mv -- "$f" "$NEXUS_SAVED/Pictures/"; moved=1; fi ;;
        "$HOME"/*) run rm -rf -- "$f" ;; esac; done < "$STATE/downloads"; fi
    for f in "$HOME"/.local/share/icons/NexusOS/.{accent,build} "$HOME"/.local/share/icons/.nexus-icons.lock "$HOME"/.local/share/icons/NexusOS-{More,More2,Own,Qt}-{dark,light} \
             "$HOME"/.local/share/icons/NexusOS-{dark,light}-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f] \
             "$HOME"/.local/share/themes/.nexus-gtk3.lock "$HOME"/.local/share/themes/.nexus-gtk3-* "$HOME"/.local/share/themes/NexusOS-{dark,light}-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]; do      # made by nexus-icons.py and nexus-gtk3.py, some for each wallpaper
        { [ ! -e "$f" ] && [ ! -L "$f" ]; } || run rm -rf -- "$f"; done
    for f in "$HOME"/.config/{quickshell/{nexus,spotlight,mission},nexusos} "$HOME"/.local/share/nautilus-python/extensions; do [ ! -d "$f" ] || run find "$f" -type d -name __pycache__ -prune -exec rm -rf {} +; done
    while read -r f; do
        [ -n "$f" ] && [ -e "$HOME/$f" ] || continue
        if [ $dry = 1 ]; then echo "  would move ~/$f to $NEXUS_SAVED"; continue; fi
        if [ -d "$HOME/$f" ]; then find "$HOME/$f" -depth -type d -empty -delete; [ -d "$HOME/$f" ] || continue; fi
        mkdir -p "$NEXUS_SAVED/${f%/*}"; mv -- "$HOME/$f" "$NEXUS_SAVED/$f"; moved=1
    done < <({ cat "$STATE/runtime" 2>/dev/null || true; echo .config/nexusos/setups; } | sort -u)      # setups: your own desktop setups
    [ $moved = 0 ] || echo "  what you made while using it (settings, notes, to-do list, chats) is now in $NEXUS_SAVED"
    if [ -e /etc/udev/rules.d/70-nexusos-uinput.rules ]; then root rm -f /etc/udev/rules.d/70-nexusos-uinput.rules; fi
    if [ -e /etc/udev/rules.d/71-nexusos-touchpad.rules ] || [ -e /usr/local/lib/nexusos/touchpad-res ]; then
        root rm -f /etc/udev/rules.d/71-nexusos-touchpad.rules /usr/local/lib/nexusos/touchpad-res
        if [ -d /usr/local/lib/nexusos ]; then root rmdir --ignore-fail-on-non-empty /usr/local/lib/nexusos; fi
    fi
    if [ -e "$STATE/greetd-enabled" ]; then
        echo "  The login screen greetd was set up by this installer."
        other=0; if systemctl -q is-enabled greetd 2>/dev/null; then root systemctl disable greetd
        elif systemctl -q is-enabled display-manager 2>/dev/null; then other=1; fi      # you chose another login screen since: it needs the graphical start
        if [ -e /etc/systemd/system.conf.d/nexusos-quiet.conf ]; then root rm /etc/systemd/system.conf.d/nexusos-quiet.conf; fi
        if [ -e /usr/local/bin/nexus-start-desktop ]; then root rm /usr/local/bin/nexus-start-desktop; fi
        if [ -e /etc/greetd/config.toml.before-nexusos ]; then root mv /etc/greetd/config.toml.before-nexusos /etc/greetd/config.toml; fi
        if [ $other = 0 ] && [ -s "$STATE/default-target" ]; then root systemctl set-default "$(cat "$STATE/default-target")"; fi
    fi
    ppa_new_pk=() ppa_old_pk=() series=$(os VERSION_CODENAME)
    if [ -e "$PPA_LIST" ]; then
        while read -r p _; do
            if grep -qxF "$p" "$STATE/installed-before-ppa" 2>/dev/null; then ppa_old_pk+=("$p/$series"); else ppa_new_pk+=("$p"); fi
        done < <(from_ppa)
        say "Removing the package source ppa:cppiber/hyprland"
        if [ $dry = 1 ]; then echo "  would remove $PPA_LIST, $PPA_KEY and $PPA_PIN"; else remove_ppa || left+=("sudo rm -f $PPA_LIST $PPA_KEY $PPA_PIN"); fi
    fi
    pk=""; if [ -s "$STATE/packages-added" ]; then while read -r p; do ! installed "$p" || pk+="$p "; done < "$STATE/packages-added"; fi
    if [ -L "$STATE/kdeglobals" ]; then run cp -a "$STATE/kdeglobals" "$HOME/.config/kdeglobals"      # of an earlier version
    elif [ -e "$STATE/kdeglobals" ]; then
        if [ $dry = 0 ] && [ -e "$HOME/.config/kdeglobals" ] && ! cmp -s "$STATE/kdeglobals" "$HOME/.config/kdeglobals"; then      # NexusOS writes into it, but so do you
            mkdir -p "$NEXUS_SAVED/.config"; cp -pL "$HOME/.config/kdeglobals" "$NEXUS_SAVED/.config/kdeglobals"
            echo "  the KDE colours and settings of now are in $NEXUS_SAVED/.config/kdeglobals"; fi
        [ -e "$HOME/.config/kdeglobals" ] || run rm -f "$HOME/.config/kdeglobals"      # a link to nothing
        run cp -p "$STATE/kdeglobals" "$HOME/.config/kdeglobals"
    fi
    python3 -I "$D/lib/files.py" uninstall "$HOME" "$STATE" "${dryflag[@]}"
    run rm -rf -- "$DL"
    if [ $dry = 0 ]; then
        systemctl --user daemon-reload 2>/dev/null || true
        fc-cache -f "$HOME/.local/share/fonts" 2>/dev/null || true
        [ ! -e "$HOME/.local/share/applications/mimeinfo.cache" ] || update-desktop-database -q "$HOME/.local/share/applications" 2>/dev/null || true
    fi
    if [ ${#ppa_new_pk[@]} -gt 0 ]; then
        printf '\nThese packages came from the PPA and get no more updates. To remove them:\n  sudo apt-get remove %s\n' "${ppa_new_pk[*]}"
    fi
    if [ ${#ppa_old_pk[@]} -gt 0 ]; then
        printf '\nYou had these before in the Ubuntu version. To go back to it:\n  sudo apt-get install --allow-downgrades %s\n' "${ppa_old_pk[*]}"
    fi
    [ -z "$pk" ] || printf '\nThe apt packages stay. To remove the ones this installer added:\n  sudo apt-get remove %s\n' "$pk"
    [ ${#left[@]} = 0 ] || { printf '\nThese parts of the system could not be put back. An administrator can do it with:\n'; printf '  %s\n' "${left[@]}"; }
    exit 0
fi

# ------------------------------------------------------------------ doctor: what is missing?
shared() { FILES="$D/lib/files.py"; . "$D/../lib/install.sh"; }      # in a subshell: what both installers do the same way
nvidia() { local d; for d in "${NEXUS_PCI:-/sys/bus/pci/devices}"/*; do
    [ "$(cat "$d/vendor" 2>/dev/null)" = 0x10de ] && [[ $(cat "$d/class" 2>/dev/null) = 0x03* ]] && return 0; done; return 1; }
doctor() {
    local bad=0 c p f v; miss() { echo "  missing: $1"; bad=1; }
    export PATH="$HOME/.local/bin:$PATH"
    for c in Hyprland start-hyprland hyprctl hyprlock hypridle hyprpicker qs matugen kitty fish fuzzel starship nautilus wpctl playerctl brightnessctl \
             cliphist wl-copy grim slurp swappy wf-recorder jq fzf notify-send qalc tesseract cava btop fastfetch; do
        command -v "$c" >/dev/null || miss "the command $c"
    done
    v=$("$HOME/.local/bin/nexus-pkg" version hyprland 2>/dev/null); at_least "$v" 0.56 || miss "Hyprland 0.56 or newer (found ${v:-none})"
    v=$(qs --version 2>&1 | sed -nE 's/^[Qq]uickshell v?([0-9.]+).*/\1/p' | head -1); at_least "$v" 0.3 || miss "Quickshell 0.3 or newer that starts (found ${v:-none})"
    for f in "Material Symbols Rounded" "JetBrains Mono NF" "Google Sans Flex" "Readex Pro" "Rubik" "Space Grotesk"; do [ -n "$(fc-list "$f")" ] || miss "the font $f"; done
    for f in .config/hypr/hyprland.lua .config/quickshell/nexus/shell.qml .config/nexusos/config.json .local/bin/nexus-pkg \
             .local/state/quickshell/user/generated/material_colors.scss .local/state/quickshell/user/generated/colors.json; do [ -s "$HOME/$f" ] || miss "$HOME/$f"; done
    for f in /etc/udev/rules.d/70-nexusos-uinput.rules /etc/udev/rules.d/71-nexusos-touchpad.rules; do [ -e $f ] || miss "$f (on-screen keyboard, pointer speed of the touchpad)"; done
    "$VENV/bin/python3" -c 'import materialyoucolor' 2>/dev/null || miss "the Python library materialyoucolor (colours from the wallpaper)"
    if [ "${C[plugins]}" = yes ] && [ "$release" != 26.10 ]; then
        for p in hyprbars snapdrag xdgminimize shakecursor; do [ -e "$HOME/.local/lib/hypr/lib$p.so" ] || miss "the Hyprland plugin $p (the desktop works without it)"; done
    fi
    command -v nmcli >/dev/null || echo "  note: NetworkManager is not installed, so the Wi-Fi and network panels stay empty. This installer does not change networking."
    if nvidia; then
        echo "  note: this computer has an NVIDIA card. Install the driver first with 'sudo ubuntu-drivers install' and restart;"
        echo "        this installer does not touch drivers."
    fi
    if [ -e "$D/../lib/install.sh" ] && (shared; other_folders; problems); then bad=1; fi
    [ $bad = 0 ] && echo "  nothing is missing"
    return $bad
}
if [ "$action" != check ] && [ -s "$STATE/choices" ]; then read_choices "$STATE/choices" own; C[use_ppa]=no C[login_manager]=no; fi
if [ "$action" = doctor ]; then say "Looking for missing parts"; doctor && exit 0 || exit 1; fi
if [ "$action" = back ] || [ "$action" = report ]; then
    [ -e "$D/../lib/install.sh" ] || die "this needs the whole NexusOS folder, not only ubuntu/."
    if [ "$action" = back ]; then [ "$release" != 26.10 ] || C[plugins]=no; (shared; go_back); exit 0; fi
    f=$({ doctor || true; } 2>&1 | python3 -I "$D/../lib/report.py" "$(dirname "$D")") || exit 1
    echo "The report is in $f"; echo "It is meant to hold no personal data. Read it before you send it."; exit 0
fi

if [ "$action" = update ]; then
    [ ! -e "$D/../.git" ] || git --version >/dev/null 2>&1 || die "git is missing: sudo apt-get install git. Nothing was changed."
    [ ! -e "$D/../.git" ] || git -C "$D" rev-parse >/dev/null || die "git does not work in $D (see above). Nothing was changed."
    if git -C "$D" ls-files --error-unmatch install-ubuntu.sh >/dev/null 2>&1; then      # not: a copy inside some other repository
        run git -C "$D" pull --ff-only 9<&- || die "git pull failed; nothing was changed."
        # the new version of this script does the rest
        args=(install); [ $dry = 0 ] || args+=(--dry-run); [ $yes = 0 ] || args+=(--yes); [ -z "$preset" ] || args+=(--preset "$preset")
        [ "${o_ppa:-0}" = 0 ] || args+=(--use-ppa); [ "${o_lm:-0}" = 0 ] || args+=(--login-manager)
        exec "$D/install-ubuntu.sh" "${args[@]}"
    else echo "This folder is not a git clone: installing the version that is in it."; fi
    echo "(System packages are updated by nexus-update, or on the Updates page in Settings.)"
fi
[ -z "$preset" ] || read_choices "$preset"
[ "${o_ppa:-0}" = 0 ] || C[use_ppa]=yes
[ "${o_lm:-0}" = 0 ] || C[login_manager]=yes

# ------------------------------------------------------------------ can it run here?
# The Lua config needs Hyprland 0.56, the shell Quickshell 0.3.
say "Checking $(os PRETTY_NAME)"
nvidia && echo "  NVIDIA card found: install its driver first (sudo ubuntu-drivers install). This installer does not touch drivers."
ppa=0
[ "$release" = 26.04 ] && ! at_least "$(candidate hyprland)" 0.56 && ppa=1
for f in lib/install.sh packages/70-nexusos-uinput.rules packages/71-nexusos-touchpad.rules packages/touchpad-res; do
    [ -e "$D/../$f" ] || die "this needs the whole NexusOS folder, not only ubuntu/: $f is not there. Nothing was changed."; done
(shared; other_folders)
if [ "$action" = check ]; then
    if [ "$release" = 26.04 ]; then
        echo "  supported, with two extras: Hyprland 0.57 from ppa:cppiber/hyprland (a package source not made by Ubuntu; only with your yes)"
        echo "  and Quickshell compiled on this computer (10 to 30 minutes)"
    elif [ "$release" = 26.10 ]; then echo "  supported, without window title bars, drag-to-edge snapping and the minimize button in GTK apps (Hyprland 0.56)"
    else echo "  supported"; fi
    exit 0
fi
command -v python3 >/dev/null || die "python3 is missing: sudo apt-get install python3. Nothing was changed."
# the files to copy: built from the repository's home/ next to this folder (always fresh, so an update is never stale), or a ready tree/
TREE="$D/tree"
if [ -d "$D/../home/.config/hypr" ]; then
    echo "  preparing the files (this can take half a minute)"
    work=$(mktemp -d "${TMPDIR:-/var/tmp}/nexusos.XXXXXX"); TREE="$work/tree"
    "$D/make-tree.sh" "$D/../home" "$TREE" >/dev/null || die "the files to install could not be prepared (see above). Nothing was changed."
fi
[ -d "$TREE/.config/hypr" ] || die "neither ../home nor tree/ is there: this copy of NexusOS is not complete. Nothing was changed."
# would the files fit? Known before any package is installed
filesplan=$(python3 -I "$D/lib/files.py" install "$TREE" "$HOME" "$STATE" --dry-run) || die "the files cannot be copied into your home folder (see above)."
if [ $ppa = 0 ]; then
    lacking() { ! at_least "$(candidate hyprland)" 0.56 || { [ "$release" != 26.04 ] && ! at_least "$(candidate quickshell)" 0.3; }; }
    if lacking && [ $dry = 0 ]; then need_sudo; sudo apt-get update || true; fi
    if lacking; then die "apt does not offer Hyprland 0.56 and Quickshell 0.3. Run 'sudo apt-get update' and check that 'universe' is enabled. Nothing was changed."; fi
fi

# ------------------------------------------------------------------ choices
offer=("${CHOICES[@]}"); [ "$release" != 26.10 ] || offer=("${CHOICES[@]:1}")     # plugins, the first one, are not possible there
if [ $dry = 0 ] && [ $yes = 0 ] && [ -z "$preset" ] && [ -t 0 ]; then
    while :; do
        say "What do you want? Type a number to switch it, Enter to go on"
        i=0; for k in "${offer[@]}"; do i=$((i + 1)); printf '  %s  [%s] %s\n' $i "$([ "${C[$k]}" = yes ] && echo x || echo ' ')" "${TXT[$k]}"; done
        read -rp "> " r || die "nothing was changed."
        [ -n "$r" ] || break
        for n in $r; do [[ $n =~ ^[1-9]$ ]] && [ "$n" -le ${#offer[@]} ] || continue
            k=${offer[n - 1]}; if [ "${C[$k]}" = yes ]; then C[$k]=no; else C[$k]=yes; fi; done
    done
fi
if [ $ppa = 1 ]; then
    say "Ubuntu 26.04 needs one extra package source"
    echo "  Ubuntu 26.04 comes with Hyprland 0.53, which is too old. A newer one is in ppa:cppiber/hyprland."
    echo "  A PPA is made by a private person, not by Ubuntu: you trust that person with updates that run as root."
    echo "  Only Hyprland and the libraries it needs are allowed from it. Uninstalling NexusOS removes it again."
    if [ "${C[use_ppa]}" = no ] && { [ $yes = 1 ] || [ $dry = 1 ] || ! ask "  Add this package source?"; }; then
        if [ $dry = 1 ]; then echo "  (dry run: a real install stops here unless you say yes or give --use-ppa)"
        else die "without it NexusOS cannot run on Ubuntu 26.04 (to allow it: --use-ppa). Nothing was changed."; fi
    fi
fi

# ------------------------------------------------------------------ packages
plugins=0; [ "${C[plugins]}" = yes ] && [ "$release" != 26.10 ] && plugins=1
[ "$release" != 26.10 ] || echo "  Hyprland 0.56 on Ubuntu 26.10: no window title bars, drag-to-edge snapping or minimize button in GTK apps (SUPER+CTRL+H minimizes, SUPER+arrows snap)."
if [ $ppa = 1 ] && [ $dry = 0 ]; then
    say "Adding ppa:cppiber/hyprland"
    before=$(mktemp); dpkg-query -W -f '${db:Status-Status} ${Package}\n' | sed -n 's/^installed //p' > "$before"
    need_sudo; ppa_new=1; add_ppa; sudo apt-get update || die "the package lists could not be updated."
    at_least "$(candidate hyprland)" 0.56 || die "the PPA offers no Hyprland 0.56 or newer."
fi
if [ $dry = 0 ] && [ -e "$PPA_LIST" ] && ! ppa_pin | cmp -s - "$PPA_PIN"; then need_sudo; ppa_pin | (umask 022; sudo tee "$PPA_PIN" >/dev/null); fi     # changed in this version
buildqs=0; [ "$release" = 26.04 ] && [ -z "$(candidate quickshell)" ] && buildqs=1
need=() opt=() group=""
while read -r l; do
    case "$l" in ""|\#*) continue ;; "["*) group=$l; continue ;; esac
    case "$group" in
        "[plugins]") [ $plugins = 1 ] || continue ;;
        "[plugins-ppa]") [ $plugins = 1 ] && [ "$release" = 26.04 ] || continue ;;
        "[quickshell-build]") [ $buildqs = 1 ] || continue ;;
        "[bluetooth]"|"[extra_apps]"|"[cjk_fonts]") g=${group#[}; [ "${C[${g%]}]}" = yes ] || continue ;;
    esac
    [ "$l" = quickshell ] && [ $buildqs = 1 ] && continue
    [ "$l" = "hyprland-dev" ] && [ "$release" = 26.04 ] && continue     # the PPA's hyprland has the headers; Ubuntu's are for 0.53
    case "$l" in "? "*) opt+=("${l#\? }") ;; *) need+=("$l") ;; esac
done < "$D/packages/ubuntu.txt"
sim() { LC_ALL=C apt-get -s -qq install --no-remove --no-install-recommends "$@" 2>&1; }
missing=(); for p in "${need[@]}"; do installed "$p" || missing+=("$p"); done
# also when one is installed that is too old
at_least "$(version hyprland || true)" 0.56 || missing+=(hyprland)
[ $buildqs = 1 ] || at_least "$(version quickshell || true)" 0.3 || missing+=(quickshell)
if ! out=$(sim "${need[@]}"); then
    printf '%s\n' "$out" | grep -E '^E:|Depends|Conflicts|not (going|installable)' | head -20 >&2 || true
    if [ $ppa = 1 ] && [ $dry = 1 ]; then echo "  (this can only be checked once the PPA is there)"; else die "apt cannot install the packages without removing something (see above)."; fi
fi
new=(); for p in "${opt[@]}"; do installed "$p" || { if [ -n "$(candidate "$p")" ]; then new+=("$p"); else echo "  skipping optional package $p"; fi; }; done
if [ ${#new[@]} -gt 0 ]; then
    if sim "${need[@]}" "${new[@]}" >/dev/null; then missing+=("${new[@]}")
    else for p in "${new[@]}"; do if sim "${need[@]}" "${missing[@]}" "$p" >/dev/null; then missing+=("$p"); else echo "  skipping optional package $p"; fi; done; fi
fi
if [ ${#missing[@]} -gt 0 ]; then mapfile -t missing < <(printf '%s\n' "${missing[@]}" | sort -u); fi
greetd=0
if [ -s /etc/X11/default-display-manager ] || systemctl -q is-enabled display-manager 2>/dev/null; then have_login=1; else have_login=0; fi
ours=0      # the login screen in use is the one this installer set up
if [ -e "$STATE/greetd-enabled" ] && systemctl -q is-enabled greetd 2>/dev/null; then ours=1; fi
unfinished=0; [ ! -e "$STATE/greetd-unfinished" ] || unfinished=1      # an earlier run could not finish it
if [ $have_login = 0 ] || [ $unfinished$ours = 11 ]; then
    if [ "${C[login_manager]}" = yes ] || [ $unfinished = 1 ]; then greetd=1
    elif [ $dry = 0 ] && [ $yes = 0 ]; then say "This computer has no login screen"; ! ask "  Install greetd, a small text login screen, and enable it?" || greetd=1; fi
    if [ $greetd = 1 ]; then for p in greetd tuigreet; do installed "$p" || missing+=("$p"); done; fi
fi
say "Plan"
echo "  apt: ${#missing[@]} packages to add${missing[*]:+: ${missing[*]}}" | fold -s -w 110
if [ ${#missing[@]} -gt 0 ] && out=$(sim "${missing[@]}"); then      # "Inst name [old version] (new version ...)"
    echo "       with what they need: $(grep -c '^Inst [^ ]* (' <<< "$out" || true) new, $(grep -c '^Inst [^ ]* \[' <<< "$out" || true) upgraded, none removed"
fi
files_to_fetch() { grep -v '^#' "$D/packages/downloads.tsv" | if [ "${C[extra_apps]}" = yes ]; then cat; else grep -v '^localsend'; fi; }
echo "  downloads: $(files_to_fetch | wc -l) pinned files from GitHub (sha256 checked), 1 Python package from PyPI"
[ "${C[wallpapers]}" = no ] || echo "  downloads: a wallpaper for each desktop setup, where it is not there yet"
[ $buildqs = 0 ] || echo "  build: Quickshell from its pinned source (10 to 30 minutes)"
echo "  files: into $HOME (yours are backed up in $STATE)"
printf '%s\n' "$filesplan" | sed 's/^/  /'
if [ $dry = 0 ] && [ $yes = 0 ]; then
    [ -t 0 ] || die "there is no terminal to ask on. To install without questions: --yes. Nothing was changed."
    ask "Go on?" || die "nothing was changed."
fi

if [ ${#missing[@]} -gt 0 ]; then
    say "Installing packages"
    get=(apt-get install -o Acquire::Retries=5 -o Acquire::http::Pipeline-Depth=0 -o DPkg::Lock::Timeout=600 --no-remove --no-install-recommends)
    if [ $dry = 1 ]; then run sudo "${get[@]}" "${missing[@]}"
    else
        need_sudo; mkstate; save_choices; [ -z "$before" ] || cp "$before" "$STATE/installed-before-ppa"
        # written down first, so that a stopped install is complete here too; uninstall names only what is installed
        for p in "${missing[@]}"; do installed "$p" || echo "$p"; done >> "$STATE/packages-added"
        sort -u -o "$STATE/packages-added" "$STATE/packages-added"
        # Download first, up to 4 times: apt gives up on a file after an error like 400 that a bad proxy sends now and then,
        # and a file that is not there any more (404) has a new name in new package lists.
        # All in one sudo, so that a long download does not end in a second question for the password.
        # -y: the plan above was agreed to; a question here would wait for you after the long download.
        sudo sh -c 'for n in 1 2 3 4; do "$@" -y --download-only && break; [ $n = 4 ] || { echo "Some packages could not be downloaded, trying again."; sleep 5; apt-get update -q; }; done
            exec "$@" -y' sh "${get[@]}" "${missing[@]}" || die "apt failed (see above). Run the installer again, or: $0 uninstall"
    fi
fi
# the on-screen keyboard: see the comment in the file
if ! cmp -s "$D/../packages/70-nexusos-uinput.rules" /etc/udev/rules.d/70-nexusos-uinput.rules; then
    if [ $dry = 1 ]; then echo "  would add /etc/udev/rules.d/70-nexusos-uinput.rules (on-screen keyboard)"
    elif mkstate && sudo install -Dm644 "$D/../packages/70-nexusos-uinput.rules" /etc/udev/rules.d/70-nexusos-uinput.rules; then sudo udevadm control --reload 2>/dev/null && sudo udevadm trigger /dev/uinput 2>/dev/null || true
    else echo "  the rule for the on-screen keyboard could not be added; run the installer again"; fi      # sudo asks again after a long download, and nobody may be there: the rest goes on
fi
# how fine the touchpad measures, for the pointer speed: see the comment in the file
if ! cmp -s "$D/../packages/71-nexusos-touchpad.rules" /etc/udev/rules.d/71-nexusos-touchpad.rules || ! cmp -s "$D/../packages/touchpad-res" /usr/local/lib/nexusos/touchpad-res; then
    if [ $dry = 1 ]; then echo "  would add /etc/udev/rules.d/71-nexusos-touchpad.rules and /usr/local/lib/nexusos/touchpad-res (pointer speed of the touchpad)"
    elif mkstate && sudo install -Dm755 "$D/../packages/touchpad-res" /usr/local/lib/nexusos/touchpad-res && sudo install -Dm644 "$D/../packages/71-nexusos-touchpad.rules" /etc/udev/rules.d/71-nexusos-touchpad.rules; then
        sudo udevadm control --reload 2>/dev/null && sudo udevadm trigger --subsystem-match=input --property-match=ID_INPUT_TOUCHPAD=1 2>/dev/null || true
    else echo "  the rule for the touchpad could not be added; run the installer again"; fi
fi
[ -z "$before" ] || rm -f "$before"; before=""
ppa_new=0      # from here on packages use it: keep it, uninstall removes it

# ------------------------------------------------------------------ files (checked and backed up before anything is written)
say "Copying files"
if [ $dry = 1 ]; then echo "  would do what the plan says"; else mkstate; python3 -I "$D/lib/files.py" install "$TREE" "$HOME" "$STATE"; fi
# what the desktop writes while it runs (to-do list, notes, chats, caches): uninstall moves it to nexusos-removed-DATE
if [ $dry = 0 ] && [ ! -e "$STATE/runtime" ]; then
    [ ! -e "$HOME/.config/kdeglobals" ] || cp -pL "$HOME/.config/kdeglobals" "$STATE/kdeglobals"      # KDE colours: ours are written into it
    for f in .local/share/nexus .local/state/{quickshell,nexus,nexus-perf,nexusos,spotlight} .config/kdeglobals .config/nexusos/{capture.json,spotlight.json,desktop-names,a11y-off,actions,ai} \
             .config/hypr/custom/displays-ui.lua; do [ -e "$HOME/$f" ] || echo "$f"; done > "$STATE/runtime.new"
    mv "$STATE/runtime.new" "$STATE/runtime"      # whole or not at all
fi
if [ $dry = 0 ]; then save_choices; fi

# ------------------------------------------------------------------ tools that apt does not have
fetch() { # name [installed] -> prints the path of the verified file; that is "installed" when it is this version already
    exec 9<&-      # always called as $(fetch ...): a download that outlives a killed installer must not hold the lock
    local n v s u f; IFS=$'\t' read -r n v s u < <(grep -P "^\Q$1\E\t" "$D/packages/downloads.tsv"); f="$DL/$n-$v"
    if [ -n "${2:-}" ] && echo "$s  $2" | sha256sum -c --status >/dev/null 2>&1; then echo "$2"; return 0; fi
    if ! echo "$s  $f" | sha256sum -c --status >/dev/null 2>&1; then
        mkdir -p "$DL"; curl -fsSL --proto '=https' --connect-timeout 15 --speed-limit 1000 --speed-time 60 --max-filesize 500M --retry 6 --retry-delay 3 --retry-all-errors -o "$f.part" "$u" >&2 || return 1
        echo "$s  $f.part" | sha256sum -c --status >/dev/null 2>&1 || { rm -f "$f.part"; echo "  $n: wrong sha256, refused" >&2; return 1; }
        mv "$f.part" "$f"
    fi
    echo "$f"
}
own() { grep -qxF "$1" "$STATE/downloads" 2>/dev/null || echo "$1" >> "$STATE/downloads"; }   # removed by uninstall
mine() { { [ ! -e "$1" ] && [ ! -L "$1" ]; } || grep -qxF "$1" "$STATE/downloads" 2>/dev/null; }  # never replace yours
made() { local s; s=$(sha256sum "$1" 2>/dev/null) || return 0; grep -qxF -- "$s" "$STATE/made" 2>/dev/null || echo "$s" >> "$STATE/made"; }      # a picture as it was put there: uninstall takes out only that one
newdir() { local d=$1; while [ ! -e "$d" ]; do echo "$d" >> "$STATE/dirs"; d=$(dirname "$d"); done; mkdir -p "$1"; }
chosen_wallpaper() { python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["background"]["wallpaperPath"])' "$HOME/.config/nexusos/config.json" 2>/dev/null || true; }
# without internet and with an emptied cache, what an earlier run installed stays
old_one() { [ -e "$2" ] || die "$1 could not be downloaded; run the installer again."; echo "  $1 stays the one from before: a new one could not be downloaded"; }
say "Downloading what apt does not have"
if [ $dry = 1 ]; then files_to_fetch | awk -F'\t' '{print "  would fetch " $1 " " $2 "  " $4}'
else
    mkdir -p "$DL"; newdir "$FONTS"; newdir "$HOME/.local/bin"; newdir "$HOME/.local/share/themes"
    t=$(mktemp -d)      # "own" always comes before the copying: a half copied file is then replaced, not taken for yours
    if mine "$HOME/.local/bin/matugen"; then
        if f=$(fetch matugen); then own "$HOME/.local/bin/matugen"; tar -xzf "$f" -C "$t" --no-same-owner; install -m755 "$t/matugen" "$HOME/.local/bin/matugen"
        else old_one matugen "$HOME/.local/bin/matugen"; fi
    fi
    if [ "${C[extra_apps]}" = yes ] && mine "$HOME/.local/bin/localsend"; then
        ls="$HOME/.local/share/nexusos/localsend"; newdir "${ls%/*}"
        if f=$(fetch localsend) && dpkg-deb -x "$f" "$t/ls"; then
            own "$ls"; rm -rf "$ls"; mv "$t/ls/opt/localsend_app" "$ls"
            own "$HOME/.local/bin/localsend"; ln -sfn "$ls/localsend_app" "$HOME/.local/bin/localsend"
            i="$HOME/.local/share/icons/hicolor/256x256/apps"; newdir "$i"
            if mine "$i/localsend.png"; then own "$i/localsend.png"; install -m644 "$t/ls/usr/share/icons/hicolor/256x256/apps/localsend_app.png" "$i/localsend.png"; fi
        else echo "  LocalSend could not be downloaded; run the installer again to add it"; fi
    fi
    own "$FONTS"
    if f=$(fetch JetBrainsMono-Nerd); then tar -xJf "$f" -C "$FONTS" --no-same-owner --wildcards 'JetBrainsMonoNerdFont-*.ttf' OFL.txt
    else old_one "the font JetBrains Mono" "$FONTS/JetBrainsMonoNerdFont-Regular.ttf"; fi
    for n in MaterialSymbolsRounded.ttf ReadexPro.ttf Rubik.ttf SpaceGrotesk.ttf; do
        f=$(fetch "$n" "$FONTS/$n") || die "$n could not be downloaded; run the installer again."; [ "$f" = "$FONTS/$n" ] || install -m644 "$f" "$FONTS/$n"
    done
    mkdir "$t/gtk"; if f=$(fetch adw-gtk3); then tar -xJf "$f" -C "$t/gtk" --no-same-owner; else old_one "the GTK theme" "$HOME/.local/share/themes/adw-gtk3-dark"; fi
    for n in adw-gtk3 adw-gtk3-dark; do
        th="$HOME/.local/share/themes/$n"; if [ -d "$t/gtk/$n" ] && mine "$th"; then own "$th"; rm -rf "$th"; cp -r "$t/gtk/$n" "$th"; fi
        th="$HOME/.local/share/themes/NexusOS${n#adw-gtk3}"; if mine "$th"; then own "$th"; ln -sfn "$n" "$th"; fi      # the name in use, see ubuntu_overlay.py
    done
    fc-cache -f "$HOME/.local/share/fonts"
    if ! "$VENV/bin/python3" -c 'import materialyoucolor' 2>/dev/null && mine "$VENV"; then      # missing, half made, or of an older Python
        own "$VENV"; rm -rf "$VENV"; python3 -m venv --system-site-packages "$VENV"
        "$VENV/bin/pip" install -q --disable-pip-version-check --no-deps --only-binary :all: --require-hashes -r "$D/packages/python.txt" \
            || die "the Python colour library could not be installed; run the installer again."
    fi
fi

# ------------------------------------------------------------------ Quickshell, where apt has none
if [ $buildqs = 1 ]; then
    say "Building Quickshell (10 to 30 minutes)"
    if [ $dry = 1 ]; then echo "  would build it into $QS"
    elif ! mine "$HOME/.local/bin/quickshell"; then echo "  ~/.local/bin/quickshell is yours: using that one"
    else
        newdir "${QS%/*}"; own "$QS"; own "$QS.old"; own "$QS.new"
        if [ -e "$QS/built-for" ]; then "$HOME/.local/bin/nexus-build-quickshell" --if-needed; else "$HOME/.local/bin/nexus-build-quickshell"; fi \
            || die "Quickshell could not be built, and the desktop does not work without it. Run the installer again, or uninstall."
        while read -r f; do
            to="$HOME/.local/${f#"$QS"/}"; mine "$to" || continue
            newdir "${to%/*}"; own "$to"; ln -sfn "$f" "$to"
        done < <(find "$QS/bin" "$QS/share/applications" "$QS/share/icons" ! -type d 2>/dev/null)
    fi
fi

if [ $buildqs = 0 ] && [ $dry = 0 ] && [ -e "$QS/built-for" ]; then      # built on 26.04, before Ubuntu was upgraded: apt's is used now
    while read -r f; do if [ -L "$f" ] && [[ $(readlink "$f") = "$QS"/* ]]; then rm -f "$f"; fi; done < "$STATE/downloads"
    rm -rf "$QS"
fi

# ------------------------------------------------------------------ Hyprland plugins, built for the installed version
PL="$HOME/.local/lib/hypr"
if [ $plugins = 1 ]; then
    say "Building the Hyprland plugins"; built=0
    [ $dry = 1 ] || { newdir "$PL"; own "$PL/.built-for"
        [ ! -s "$PL/.built-for" ] || for p in hyprbars snapdrag xdgminimize shakecursor; do own "$PL/lib$p.so"; done      # nexus-update writes it after it built all four
        own "$PL/.shakecursor-loading"; rm -f "$PL"/.{built-for,shakecursor-loading}; }
    for p in hyprbars snapdrag xdgminimize shakecursor; do
        if [ $dry = 1 ]; then echo "  would build $p"; continue; fi
        s="$HOME/src/nexus-hyprplugins/$p"; own "$s/$p.so"; rm -f "$s/$p.so"
        if ! mine "$PL/lib$p.so"; then echo "  ~/.local/lib/hypr/lib$p.so is yours: using that one"; continue; fi
        own "$PL/lib$p.so"      # also when it does not build now: nexus-update tries again
        if make -C "$s" -s >"$DL/$p.log" 2>&1; then install -m755 "$s/$p.so" "$PL/lib$p.so"; echo "  $p built"; built=$((built + 1))
        else echo "  $p did not build (log: $DL/$p.log): the desktop works without it"; fi
    done
    [ $built != 4 ] || "$HOME/.local/bin/nexus-pkg" version hyprland > "$PL/.built-for"      # nexus-update builds them again when this changes
elif [ $dry = 0 ]; then      # switched off, or a release where they do not work: those of an earlier install must not be loaded
    for f in "$PL"/{libhyprbars.so,libsnapdrag.so,libxdgminimize.so,libshakecursor.so,.built-for}; do if [ -e "$f" ] && mine "$f"; then rm -f "$f"; fi; done
fi

# ------------------------------------------------------------------ first colours and wallpaper
gtk_look() { # keep the old theme, icons, cursor and fonts of GTK apps for uninstall (NexusOS changes some with the wallpaper); set ours if chosen
    local s k kv old first=0
    [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] || return 0
    if [ ! -s "$STATE/gsettings" ]; then
        first=1
        for k in gtk-theme icon-theme cursor-theme font-name color-scheme accent-color document-font-name monospace-font-name org.gnome.desktop.wm.preferences/titlebar-font; do
            s=org.gnome.desktop.interface; [ "$k" = "${k#*/}" ] || s=${k%/*}
            old=$(gsettings get "$s" "${k#*/}" 2>/dev/null) || continue
            case $old in "'NexusOS"*) old=$(GSETTINGS_BACKEND=memory gsettings get "$s" "${k#*/}" 2>/dev/null) || continue ;; esac      # installed without a session: these are ours already
            printf '%s\t%s\n' "$k" "$old"
        done > "$STATE/gsettings.new"
        : > "$STATE/gtk-look-off"; mv "$STATE/gsettings.new" "$STATE/gsettings"      # off until ours are set: a stopped install goes on there
    fi
    if [ "${C[gtk_look]}" = no ]; then
        if [ $first = 0 ] && [ ! -e "$STATE/gtk-look-off" ]; then      # switched off now: the old ones again, where ours are still set
            while IFS=$'\t' read -r k old; do case "$k=$(gsettings get org.gnome.desktop.interface "$k" 2>/dev/null)" in
                "gtk-theme='adw-gtk3"*|"gtk-theme='NexusOS"*|"icon-theme='NexusOS"*|"cursor-theme='Bibata-Modern-Classic'"|"font-name='Google Sans Flex"*|"color-scheme='prefer-dark'")
                    gsettings set org.gnome.desktop.interface "$k" "$old" || true ;; esac
            done < "$STATE/gsettings"
            echo "  GTK theme, icons and font are the ones from before NexusOS again"
        fi
        : > "$STATE/gtk-look-off"; return 0
    fi
    [ $first = 1 ] || [ -e "$STATE/gtk-look-off" ] || return 0
    for kv in "gtk-theme='NexusOS-dark'" "icon-theme='NexusOS'" "cursor-theme='Bibata-Modern-Classic'" "font-name='Google Sans Flex Medium 11'" "color-scheme='prefer-dark'"; do
        gsettings set org.gnome.desktop.interface "${kv%%=*}" "${kv#*=}" || true
    done
    rm -f "$STATE/gtk-look-off"
    echo "  GTK theme, icons and font set (they apply to GNOME too; uninstall puts the old ones back)"
}
gtk3_colours() { # the colours of GTK 3 programs, as a theme (nexus-gtk3.py); without a session, or with a theme of your own, in gtk.css
    local now; now=$(gsettings get org.gnome.desktop.interface gtk-theme 2>/dev/null) || now=
    [ -s "$HOME/.local/state/quickshell/user/generated/gtk-3.0.css" ] || { # an earlier version had them only in gtk.css
        ! grep -q '@define-color nx_bg #' "$HOME/.config/gtk-3.0/gtk.css" 2>/dev/null || cp "$HOME/.config/gtk-3.0/gtk.css" "$HOME/.local/state/quickshell/user/generated/gtk-3.0.css" || true; }
    case $now in
        "'adw-gtk3"*|"'NexusOS"*|"'HighContrast"*) python3 "$HOME/.config/nexusos/theme/nexus-gtk3.py" ;;
        *) env -u DBUS_SESSION_BUS_ADDRESS python3 "$HOME/.config/nexusos/theme/nexus-gtk3.py" ;;
    esac || echo "  the colours of GTK 3 programs were not set; they are at the next change of wallpaper or light and dark"
}
setup_wallpapers() { # the picture of each desktop setup; without internet the setups keep the wallpaper that is there
    local f sum to n=0 had=0 lost=0 dir="$HOME/Pictures/Wallpapers/nexusos"
    while IFS=$'\t' read -r f sum; do
        to="$dir/${f##*/}"
        if [ -e "$to" ] || [ -L "$to" ]; then had=$((had + 1))
            ! grep -qxF "$to" "$STATE/downloads" 2>/dev/null || [ "$(sha256sum < "$to")" != "$sum  -" ] || made "$to"      # of an earlier version, which did not write it down
            continue; fi
        newdir "$dir" 2>/dev/null || { lost=$((lost + 1)); continue; }
        own "$to"; own "$to.part"
        if curl -fsL --proto '=https' --connect-timeout 10 --speed-limit 1000 --speed-time 60 --max-filesize 100M --retry 2 -o "$to.part" "$COLLECTION/$f" && echo "$sum  $to.part" | sha256sum -c --status >/dev/null 2>&1
        then mv "$to.part" "$to"; made "$to"; n=$((n + 1)); else rm -f "$to.part"; lost=$((lost + 1)); fi
    done < <(python3 -I - "$HOME/.config/quickshell/nexus/setups" <<'PY'
import json, pathlib, sys
for p in sorted(pathlib.Path(sys.argv[1]).glob("*/setup.json")):
    w = json.loads(p.read_text()).get("wallpaper") or {}
    if w.get("sha256"): print(w["file"], w["sha256"], sep="\t")
PY
)
    echo "  $n wallpapers downloaded$([ $had = 0 ] || echo ", $had already there")$([ $lost = 0 ] || echo ", $lost not available now: the desktop gets them when it needs them")"
    echo "  More: Settings > Wallpaper > Get more"
}
if [ $dry = 0 ]; then
    say "Wallpaper and colours"
    w="$HOME/Pictures/Wallpapers/nexusos.png"
    if [ ! -e "$w" ]; then
        if newdir "${w%/*}" 2>/dev/null; then own "$w"; own "$w.part"
        else echo "  no pictures could be put in ${w%/*} (a link to a drive that is not there?); run the installer again when it can be used"; w="$t/nexusos.png"; fi
        if "$(command -v magick || command -v convert)" -size 2560x1440 -define gradient:angle=135 'gradient:#23324f-#7a5a68' "png:$w.part" && mv "$w.part" "$w"; then [ "$w" = "$t/nexusos.png" ] || made "$w"
        else rm -f "$w.part"; echo "  the first wallpaper could not be made"; fi
    fi
    G="$HOME/.local/state/quickshell/user/generated"
    [ ! "$G/colors.json" -nt "$STATE/colours-unfinished" ] || rm -f "$STATE/colours-unfinished"      # you chose a wallpaper since
    if [ ! -s "$G/material_colors.scss" ] || [ ! -s "$G/colors.json" ] || [ -e "$STATE/colours-unfinished" ]; then
        ! mine "$G" || own "$G"      # another desktop of the same family keeps its pictures there too
        mkdir -p "$G/wallpaper"
        if [ -s "$G/material_colors.scss" ]; then      # only a part is missing: from the picture that is in use, not the first one
            chosen=$(chosen_wallpaper); [ ! -f "$chosen" ] || w=$chosen
            echo "  the colours are made again, dark. Something else before? Choose it again in Settings > Wallpaper"
        fi
        # runs without a session: what talks to Hyprland or D-Bus is skipped and happens at the first theme change
        ( export PATH="$HOME/.local/bin:$PATH"
          matugen -q --source-color-index 0 image "$w" --mode dark --type scheme-tonal-spot &&
          "$VENV/bin/python3" "$HOME/.config/quickshell/nexus/scripts/colors/generate_colors_material.py" --path "$w" --mode dark --scheme scheme-tonal-spot \
              --termscheme "$HOME/.config/quickshell/nexus/scripts/colors/terminal/scheme-base.json" --blend_bg_fg > "$G/material_colors.scss.new" && mv "$G/material_colors.scss.new" "$G/material_colors.scss" &&
          "$HOME/.config/quickshell/nexus/scripts/colors/applycolor.sh" >/dev/null 2>&1 &&
          python3 "$HOME/.config/nexusos/theme/nexus-qt.py" >/dev/null 2>&1
        ) 9<&- && rm -f "$STATE/colours-unfinished" && echo "  done" || { : > "$STATE/colours-unfinished"; echo "  some colours could not be generated; choose a wallpaper in Settings after logging in"; }
    fi
    [ "${C[wallpapers]}" = no ] || setup_wallpapers
    if [ "${C[gtk_look]}" = yes ] && [ -e "$STATE/gsettings" ] && [ ! -e "$STATE/gtk-look-off" ] && [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then      # an earlier version set the theme under its own name
        case "$(gsettings get org.gnome.desktop.interface gtk-theme 2>/dev/null)" in
            "'adw-gtk3-dark'") gsettings set org.gnome.desktop.interface gtk-theme NexusOS-dark || true ;;
            "'adw-gtk3'") gsettings set org.gnome.desktop.interface gtk-theme NexusOS || true ;;
        esac
    fi
    gtk_look 9<&-
    gtk3_colours 9<&-
    for f in mimeinfo intent; do f="$HOME/.local/share/applications/$f.cache"; [ -e "$f" ] || own "$f"; done
    update-desktop-database -q "$HOME/.local/share/applications" 2>/dev/null || true    # else a sandboxed program finds no app for Word files, phone numbers ...
    systemctl --user daemon-reload 2>/dev/null || true
fi

# ------------------------------------------------------------------ login
say "Logging in"
# What the desktop writes while it starts goes to the journal, not over the screen. When it ends at once, the reason is shown.
starter_text() {
    cat <<'END'
#!/bin/sh
# NexusOS: starts the desktop from the text sign-in. Its messages: journalctl -b -t hyprland
begin=$(date +%s)
# through a shell: when the program is missing, that is in the messages too
systemd-cat -t hyprland sh -c 'exec start-hyprland'
[ $(($(date +%s) - begin)) -lt 15 ] || exit 0
sleep 1 # the journal is a moment behind
clear
printf 'The desktop did not start. The last messages:\n\n'
journalctl -q -b -t hyprland -o cat --since "@$begin" -n 12 --no-pager 2>/dev/null | cut -c1-150
printf '\nMore: Ctrl+Alt+F3, sign in there and type   journalctl -b -t hyprland\nPress Enter to go back to the sign-in. '
read -r _
END
}
session_starter() { starter_text | (umask 022; sudo tee /usr/local/bin/nexus-start-desktop >/dev/null) && sudo chmod 755 /usr/local/bin/nexus-start-desktop; }
# Starting or stopping the computer lists what it does only when something fails or takes long (systemd-system.conf: ShowStatus=auto)
quiet_status() {
    [ -e /etc/systemd/system.conf.d/nexusos-quiet.conf ] && return 0
    (umask 022; sudo mkdir -p /etc/systemd/system.conf.d && printf '[Manager]\nShowStatus=auto\n' | sudo tee /etc/systemd/system.conf.d/nexusos-quiet.conf >/dev/null)
}
login_screen() {
    if [ -e /etc/greetd/config.toml ] && [ ! -e /etc/greetd/config.toml.before-nexusos ]; then sudo cp -a /etc/greetd/config.toml /etc/greetd/config.toml.before-nexusos || return 1; fi
    local user; user=$(getent passwd _greetd greeter | head -1 | cut -d: -f1) || true      # getent fails when one of the two is not there
    [ -e "$STATE/greetd-enabled" ] || systemctl get-default > "$STATE/default-target" 2>/dev/null || true
    touch "$STATE/greetd-enabled" "$STATE/greetd-unfinished"
    session_starter || return 1
    printf '[terminal]\nvt = 7\n\n[default_session]\ncommand = "tuigreet --time --remember --asterisks --greeting '\''Welcome. Type your name, press Enter, then your password.'\'' --cmd /usr/local/bin/nexus-start-desktop"\nuser = "%s"\n' "${user:-_greetd}" | (umask 022; sudo tee /etc/greetd/config.toml >/dev/null) \
        && sudo systemctl enable greetd && sudo systemctl set-default graphical.target && quiet_status && rm -f "$STATE/greetd-unfinished"
}
if [ $greetd = 0 ] && [ $ours = 1 ]; then echo "  The login screen greetd is set up: after you sign in, the desktop starts."
    [ $dry = 1 ] || starter_text | cmp -s - /usr/local/bin/nexus-start-desktop || session_starter || echo "  its start program could not be brought up to date; run the installer again"
elif [ $have_login = 1 ] && [ $greetd = 0 ]; then echo "  You already have a login screen: choose \"Hyprland\" there (not the uwsm-managed entry)."
elif [ $greetd = 0 ]; then echo "  There is no login screen. You can log in on a text console and run: start-hyprland"
elif [ $dry = 1 ]; then echo "  would set up the login screen greetd"
elif login_screen; then echo "  The login screen greetd starts at the next boot."
else echo "  The login screen could not be set up. Run the installer again; until then log in on a text console and run: start-hyprland"; fi
if [ $dry = 1 ]; then say "Dry run: nothing was changed"; exit 0; fi
say "Looking for missing parts"
[ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] || echo "  Log out and in again to use the new version everywhere."
if doctor; then say "Done. Your own settings go in ~/.config/nexusos/my. Uninstall: $D/install-ubuntu.sh uninstall"
else say "Installed, but the parts above are missing. Run the installer again, or: $D/install-ubuntu.sh doctor"; exit 2; fi
