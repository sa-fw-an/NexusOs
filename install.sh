#!/bin/bash
# NexusOS installer for Arch Linux. On Ubuntu it starts ubuntu/install-ubuntu.sh with the same options.
#   ./install.sh [install] [options]    install, or update after getting a new version of this folder
#   ./install.sh update [options]       get the new version (git pull) and install it
#   ./install.sh check                  can this computer run it? changes nothing
#   ./install.sh back [--dry-run]       the version before the last update again (files only, no packages)
#   ./install.sh doctor                 after installing: lists what is missing or wrong
#   ./install.sh report                 write a file for a bug report, without personal data
#   ./install.sh uninstall [--dry-run]  put your old files back
# Options:
#   --dry-run         only show what would happen
#   --yes             no questions: the default choices (or your last ones), and pacman does not ask either
#   --preset FILE     take the choices from FILE (lines like "bluetooth=no"), for installs without questions together with --yes
#   --login-manager   install greetd, a small login screen, if there is none
# Missing packages are installed with "pacman -Syu", which also updates the system: Arch does not support anything less.
# Never touched: disks, boot loader, kernel, drivers, SSH, network settings, package sources.
set -euo pipefail
D=$(dirname "$(readlink -f "$0")")
export PATH="/usr/bin:$PATH"          # the Python and compiler of the system, not those of conda, pyenv or Homebrew
if ( . "${NEXUS_OS_RELEASE:-/etc/os-release}"; [ "${ID:-}" = ubuntu ] ); then exec "$D/ubuntu/install-ubuntu.sh" "$@"; fi
FILES="$D/ubuntu/lib/files.py"        # copies with a backup, never over a file you changed
DOWNLOADS=("$D/packages/downloads.tsv" "$D/ubuntu/packages/downloads.tsv")
dry=0 yes=0 action=install preset="" work="" o_lm=0
CHOICES=(plugins bluetooth extra_apps cjk_fonts gtk_look wallpapers)
declare -A C=([plugins]=yes [bluetooth]=yes [extra_apps]=yes [cjk_fonts]=yes [gtk_look]=yes [wallpapers]=yes [login_manager]=no)
declare -A TXT=(
    [plugins]="Window title bars and drag-to-edge snapping (compiled here)"
    [bluetooth]="Bluetooth"
    [extra_apps]="More apps: text editor, picture, document and video viewer, file previews, screen reader"
    [cjk_fonts]="Chinese, Japanese and Korean fonts"
    [gtk_look]="Use the NexusOS theme, icons and font in GTK apps (changes GNOME too)"
    [wallpapers]="A wallpaper for each desktop setup (more later in Settings > Wallpaper > Get more)")
[ -n "${HOME:-}" ] && [ -d "$HOME" ] || { printf '\nStopped: HOME is not set.\n' >&2; exit 1; }
. "$D/lib/install.sh"
trap '[ -z "$work" ] || rm -rf "$work"' EXIT
trap 'exit 130' INT TERM

while [ $# -gt 0 ]; do case "$1" in
    --dry-run) dry=1 ;; --yes|-y) yes=1 ;; --login-manager) o_lm=1 ;;
    --preset) [ -f "${2:-}" ] || die "--preset needs a file."; preset=$2; shift ;;
    install|update|back|check|doctor|report|uninstall) action=$1 ;;
    -h|--help) sed -n '2,/^set -/{/^set -/d;s/^# \{0,1\}//;p}' "$0"; exit 0 ;;
    *) echo "unknown option: $1 (see --help)" >&2; exit 64 ;;
esac; shift; done

# ------------------------------------------------------------------ which system is this?
[ "$(id -u)" != 0 ] || die "run this as your normal user; it asks for sudo when it needs it."
if [ "$action" != uninstall ]; then
    case " $(os ID) $(os ID_LIKE) " in *" arch "*) ;; *) false ;; esac && command -v pacman >/dev/null && [ "$(uname -m)" = x86_64 ] \
        || die "NexusOS supports Arch Linux and Ubuntu 26.04, 26.10 and 27.04 on 64-bit PCs only. Nothing was changed."
fi
version() { pacman -Q "$1" 2>/dev/null | sed 's/^[^ ]* //;s/^[0-9]*://;s/-[^-]*$//'; }
offered() { { LC_ALL=C pacman -Si "$1" 2>/dev/null | sed -n 's/^Version *: *//p' | head -1 | sed 's/^[0-9]*://;s/-[^-]*$//'; } || true; }
at_least() { [ -n "$1" ] && [ "$(vercmp "$1" "$2")" -ge 0 ]; }

case "$action" in install|update|back|uninstall) [ $dry = 1 ] || one_only ;; esac

# ------------------------------------------------------------------ uninstall
if [ "$action" = uninstall ]; then
    [ -d "$STATE" ] || die "NexusOS is not installed here ($STATE is missing)."
    [ $dry = 1 ] || { [ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] && ! pgrep -u "$(id -u)" -x Hyprland >/dev/null 2>&1; } || die "you are using NexusOS now, or it still runs on another screen (Ctrl+Alt+F1 to F7), and it would write its files again. Log out, choose another desktop or a text console (Ctrl+Alt+F3), and run this there."
    # a damaged list of files stops it: known before anything is taken out
    python3 -I "$FILES" uninstall "$HOME" "$STATE" --dry-run >/dev/null || exit 1
    say "Removing NexusOS files and restoring yours"
    left=(); root() { run sudo "$@" || left+=("sudo $*"); }      # refused: goes on with your files, and says at the end what is left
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
        if [ -e /etc/pam.d/greetd.before-nexusos ]; then root mv /etc/pam.d/greetd.before-nexusos /etc/pam.d/greetd; fi
        if [ $other = 0 ] && [ -s "$STATE/default-target" ]; then root systemctl set-default "$(cat "$STATE/default-target")"; fi
    fi
    pk=""; [ ! -s "$STATE/packages-added" ] || pk=$(pacman -Qq $(cat "$STATE/packages-added") 2>/dev/null | tr '\n' ' ') || true
    remove_files
    [ -z "$pk" ] || printf '\nThe packages stay. To remove the ones this installer added:\n  sudo pacman -Rns %s\n' "$pk"
    [ ${#left[@]} = 0 ] || { printf '\nThese parts of the system could not be put back. An administrator can do it with:\n'; printf '  %s\n' "${left[@]}"; }
    exit 0
fi

# ------------------------------------------------------------------ doctor: what is missing?
doctor() {
    local bad=0 c f p v; miss() { echo "  missing: $1"; bad=1; }
    export PATH="$HOME/.local/bin:$PATH"
    for c in Hyprland start-hyprland hyprctl hyprlock hypridle hyprpicker qs matugen kitty fish fuzzel starship nautilus wpctl playerctl brightnessctl \
             fakeroot cliphist wl-copy grim slurp swappy wf-recorder jq fzf notify-send qalc tesseract cava btop fastfetch checkupdates; do
        command -v "$c" >/dev/null || miss "the command $c"
    done
    v=$(version hyprland); at_least "$v" 0.57 || miss "Hyprland 0.57 or newer (found ${v:-none})"
    v=$(qs --version 2>&1 | sed -nE 's/^[Qq]uickshell v?([0-9.]+).*/\1/p' | head -1); at_least "$v" 0.3 || miss "Quickshell 0.3 or newer that starts (found ${v:-none})"
    for f in "Material Symbols Rounded" "JetBrains Mono NF" "Google Sans Flex" "Readex Pro" "Rubik" "Space Grotesk"; do [ -n "$(fc-list "$f")" ] || miss "the font $f"; done
    for f in .config/hypr/hyprland.lua .config/quickshell/nexus/shell.qml .config/nexusos/config.json \
             .local/state/quickshell/user/generated/material_colors.scss .local/state/quickshell/user/generated/colors.json; do [ -s "$HOME/$f" ] || miss "$HOME/$f"; done
    for f in /etc/udev/rules.d/70-nexusos-uinput.rules /etc/udev/rules.d/71-nexusos-touchpad.rules; do [ -e $f ] || miss "$f (on-screen keyboard, pointer speed of the touchpad)"; done
    "$VENV/bin/python3" -c 'import materialyoucolor' 2>/dev/null || miss "the Python library materialyoucolor (colours from the wallpaper)"
    if [ "${C[plugins]}" = yes ]; then
        for p in hyprbars snapdrag xdgminimize shakecursor; do [ -e "$HOME/.local/lib/hypr/lib$p.so" ] || miss "the Hyprland plugin $p (the desktop works without it)"; done
    fi
    if ! command -v nmcli >/dev/null; then echo "  note: NetworkManager is not installed, so the Wi-Fi and network panels stay empty. This installer does not change networking."; fi
    if [ "${C[bluetooth]}" = yes ] && ! systemctl -q is-enabled bluetooth 2>/dev/null; then echo "  note: Bluetooth is off. To turn it on: sudo systemctl enable --now bluetooth"; fi
    other_folders
    if problems; then bad=1; fi
    [ $bad = 1 ] || echo "  nothing is missing"
    return $bad
}
if [ "$action" != check ] && [ -s "$STATE/choices" ]; then read_choices "$STATE/choices" own; C[login_manager]=no; fi
if [ "$action" = doctor ]; then say "Looking for missing parts"; if doctor; then exit 0; else exit 1; fi; fi
if [ "$action" = back ]; then go_back; exit 0; fi
if [ "$action" = report ]; then f=$({ doctor || true; } 2>&1 | python3 -I "$D/lib/report.py" "$D") || exit 1; echo "The report is in $f"; echo "It is meant to hold no personal data. Read it before you send it."; exit 0; fi

if [ "$action" = update ]; then
    [ ! -e "$D/.git" ] || git --version >/dev/null 2>&1 || die "git is missing: sudo pacman -S git. Nothing was changed."
    [ ! -e "$D/.git" ] || git -C "$D" rev-parse >/dev/null || die "git does not work in $D (see above). Nothing was changed."
    git -C "$D" ls-files --error-unmatch install.sh >/dev/null 2>&1 || die "$D is not a git clone. Get the new version yourself, then run ./install.sh in it."
    run git -C "$D" pull --ff-only 9<&- || die "git pull failed; nothing was changed."
    # the new version of this script does the rest
    args=(install); [ $dry = 0 ] || args+=(--dry-run); [ $yes = 0 ] || args+=(--yes); [ -z "$preset" ] || args+=(--preset "$preset"); [ $o_lm = 0 ] || args+=(--login-manager)
    exec "$D/install.sh" "${args[@]}"
fi
[ -z "$preset" ] || read_choices "$preset"
[ $o_lm = 0 ] || C[login_manager]=yes

# ------------------------------------------------------------------ can it run here?
say "Checking $(os PRETTY_NAME)"
[ "$(os ID)" = arch ] || echo "  Arch-based system: installing as on Arch."
other_folders
for p in hyprland:0.57 quickshell:0.3; do
    have=$(version "${p%:*}") offer=$(offered "${p%:*}")
    if at_least "$have" "${p#*:}"; then echo "  ${p%:*} $have is installed"
    elif at_least "$offer" "${p#*:}"; then echo "  ${p%:*} $offer can be installed"
    elif [ -z "$offer" ]; then echo "  ${p%:*}: not in the package lists on this computer yet; pacman -Syu gets them"
    else echo "  ${p%:*}: ${p#*:} or newer is needed, your package lists have $offer; pacman -Syu gets newer ones"; fi
done
if [ "$action" = check ]; then echo "  supported"; exit 0; fi

# ------------------------------------------------------------------ the files to copy: home/ of this repository, made fit for this user
if ! command -v python3 >/dev/null; then
    [ $dry = 0 ] || { echo "  python is not installed yet, so a dry run cannot go further: sudo pacman -S python"; exit 0; }
    die "python is missing: sudo pacman -S python. Nothing was changed."
fi
work=$(mktemp -d "${TMPDIR:-/var/tmp}/nexusos.XXXXXX"); TREE="$work/tree"; mkdir "$TREE"
echo "  preparing the files (this can take half a minute)"
mapfile -t payload < <(grep -hvE '^(#|$)' "$D/ubuntu/overlay/payload.txt" "$D/packages/files.txt" | sort -u)
gone=(); for p in "${payload[@]}"; do [ -e "$D/home/$p" ] || gone+=("$p"); done
[ ${#gone[@]} = 0 ] || die "this copy of NexusOS is not complete, missing: ${gone[*]}. Nothing was changed."
tar -C "$D/home" -c --exclude='*.bak*' --exclude='*.so' --exclude='*.o' --exclude=__pycache__ --exclude=hyprbars-csd \
    --exclude=bookmarks --exclude=fish_variables -- "${payload[@]}" | tar -C "$TREE" -x --no-same-owner || die "the files to install could not be prepared in ${work%/*} (see above; is the disk full?). Nothing was changed."
install -Dm644 "$D/ubuntu/overlay/my-README.txt" "$TREE/.config/nexusos/my/README.txt"
# default apps for folders, pictures and text; in this place the ones you choose yourself come first
install -Dm644 "$D/packages/neutral/.config/mimeapps.list" "$TREE/.local/share/applications/hyprland-mimeapps.list"
python3 -I "$D/lib/neutral.py" "$TREE" "$HOME" || die "the files to install could not be prepared (see above). Nothing was changed."
chmod -R u+rwX,go+rX,go-w "$TREE"
# would the files fit? Known before any package is installed
filesplan=$(python3 -I "$FILES" install "$TREE" "$HOME" "$STATE" --dry-run) || die "the files cannot be copied into your home folder (see above). Nothing was changed."

# ------------------------------------------------------------------ choices and packages
if [ $dry = 0 ] && [ $yes = 0 ] && [ -z "$preset" ] && [ -t 0 ]; then choose "${CHOICES[@]}"; fi
refused=$(LC_ALL=C pacman -Qi 2>/dev/null | sed -n 's/^Conflicts With *: *//p' | tr -s ' ' '\n' | grep -vx None | sort -u) || true
conflicts() { # is something installed that this package conflicts with, or that conflicts with this package (tlp with power-profiles-daemon)?
    local c i; i=$(LC_ALL=C pacman -Si "$1")
    for c in $(sed -n 's/^Conflicts With *: *//p' <<< "$i" | head -1); do [ "$c" = None ] || [ -n "$(pacman -T "$c")" ] || return 0; done
    for c in "$1" $(sed -n 's/^Provides *: *//p' <<< "$i" | head -1 | sed 's/=[^ ]*//g'); do ! grep -qxF -- "$c" <<< "$refused" || return 0; done
    return 1; }
missing=() group=""
while read -r l; do
    case "$l" in ""|\#*) continue ;; "["*) group=${l//[\[\]]/}; continue ;; esac
    [ "${C[$group]:-yes}" = yes ] || continue
    optional=0; case "$l" in "? "*) optional=1; l=${l#\? } ;; esac
    [ -n "$(pacman -T "${l%%=*}" || true)" ] || continue          # installed, or provided by something that is
    l=${l#*=}
    if [ $optional = 1 ] && [ -n "$(offered hyprland)" ]; then
        if [ -z "$(offered "$l")" ] || conflicts "$l"; then echo "  skipping optional package $l"; continue; fi
    fi
    missing+=("$l")
done < "$D/packages/desktop.txt"
# installed, but too old: the system update brings the newer one
for p in hyprland:0.57 quickshell:0.3; do
    [ "$(pacman -Qq "${p%:*}" 2>/dev/null)" = "${p%:*}" ] && ! at_least "$(version "${p%:*}")" "${p#*:}" || continue
    missing+=("${p%:*}")
done
greetd=0 have_login=0 ours=0      # ours: the login screen in use is the one this installer set up
if systemctl -q is-enabled display-manager 2>/dev/null; then have_login=1; fi
if [ -e "$STATE/greetd-enabled" ] && systemctl -q is-enabled greetd 2>/dev/null; then ours=1; fi
if [ -e "$STATE/greetd-unfinished" ] && [ $have_login = $ours ]; then greetd=1      # an earlier run could not finish it
elif [ $have_login = 1 ]; then :
elif [ "${C[login_manager]}" = yes ]; then greetd=1
elif [ $dry = 0 ] && [ $yes = 0 ]; then say "This computer has no login screen"; ! ask "  Install greetd, a small text login screen, and enable it?" || greetd=1; fi
if [ $greetd = 1 ]; then for p in greetd greetd-tuigreet; do [ -z "$(pacman -T "$p" || true)" ] || missing+=("$p"); done; fi
FONT_FILES=(MaterialSymbolsRounded.ttf ReadexPro.ttf Rubik.ttf SpaceGrotesk.ttf)
say "Plan"
if [ ${#missing[@]} = 0 ]; then echo "  packages: nothing to add"
else echo "  packages: a system update (pacman -Syu) with ${#missing[@]} to add or bring up to date: ${missing[*]}" | fold -s -w 110; fi
echo "  downloads: ${#FONT_FILES[@]} fonts and the cursor theme from GitHub (sha256 checked), 1 Python package from PyPI"
[ "${C[wallpapers]}" = no ] || echo "  downloads: a wallpaper for each desktop setup, where it is not there yet"
echo "  files: into $HOME (yours are backed up in $STATE)"
printf '%s\n' "$filesplan" | sed 's/^/  /'
if [ $dry = 0 ] && [ $yes = 0 ]; then
    [ -t 0 ] || die "there is no terminal to ask on. To install without questions: --yes. Nothing was changed."
    ask "Go on?" || die "nothing was changed."
fi
if [ ${#missing[@]} -gt 0 ]; then
    say "Installing packages"
    noconfirm=(); [ $yes = 0 ] || noconfirm=(--noconfirm)
    if [ $dry = 0 ]; then
        need_sudo; mkstate; save_choices      # written down first, so that a stopped install is complete here too; uninstall names only what is installed
        for p in "${missing[@]}"; do pacman -Qq "$p" >/dev/null 2>&1 || echo "$p"; done >> "$STATE/packages-added"
        sort -u -o "$STATE/packages-added" "$STATE/packages-added"
    fi
    run sudo pacman -Syu --needed "${noconfirm[@]}" "${missing[@]}" || die "pacman failed (see above). Your files were not changed. Run the installer again, or: $D/install.sh uninstall"
fi
if [ $dry = 0 ]; then
    at_least "$(version hyprland)" 0.57 && at_least "$(version quickshell)" 0.3 \
        || die "Hyprland 0.57 and Quickshell 0.3 are needed. Run 'sudo pacman -Syu', then this again. Your files were not changed."
fi

# the on-screen keyboard: see the comment in the file
if ! cmp -s "$D/packages/70-nexusos-uinput.rules" /etc/udev/rules.d/70-nexusos-uinput.rules; then
    if [ $dry = 1 ]; then echo "  would add /etc/udev/rules.d/70-nexusos-uinput.rules (on-screen keyboard)"
    elif mkstate && sudo install -Dm644 "$D/packages/70-nexusos-uinput.rules" /etc/udev/rules.d/70-nexusos-uinput.rules; then sudo udevadm control --reload 2>/dev/null && sudo udevadm trigger /dev/uinput 2>/dev/null || true
    else echo "  the rule for the on-screen keyboard could not be added; run the installer again"; fi      # sudo asks again after a long download, and nobody may be there: the rest goes on
fi
# how fine the touchpad measures, for the pointer speed: see the comment in the file
if ! cmp -s "$D/packages/71-nexusos-touchpad.rules" /etc/udev/rules.d/71-nexusos-touchpad.rules || ! cmp -s "$D/packages/touchpad-res" /usr/local/lib/nexusos/touchpad-res; then
    if [ $dry = 1 ]; then echo "  would add /etc/udev/rules.d/71-nexusos-touchpad.rules and /usr/local/lib/nexusos/touchpad-res (pointer speed of the touchpad)"
    elif mkstate && sudo install -Dm755 "$D/packages/touchpad-res" /usr/local/lib/nexusos/touchpad-res && sudo install -Dm644 "$D/packages/71-nexusos-touchpad.rules" /etc/udev/rules.d/71-nexusos-touchpad.rules; then
        sudo udevadm control --reload 2>/dev/null && sudo udevadm trigger --subsystem-match=input --property-match=ID_INPUT_TOUCHPAD=1 2>/dev/null || true
    else echo "  the rule for the touchpad could not be added; run the installer again"; fi
fi

# ------------------------------------------------------------------ files (checked and backed up before anything is written)
say "Copying files"
if [ $dry = 1 ]; then echo "  would do what the plan says"
else
    mkstate; python3 -I "$FILES" install "$TREE" "$HOME" "$STATE"
    note_runtime
    save_choices
fi

say "Downloading what the repositories do not have"
if [ $dry = 1 ]; then echo "  would fetch ${FONT_FILES[*]} Bibata-Modern-Classic materialyoucolor"
else
    mkdir -p "$DL"; newdir "$FONTS"; newdir "$HOME/.local/share/themes"; own "$FONTS"
    for n in "${FONT_FILES[@]}"; do f=$(fetch "$n" "$FONTS/$n") || die "$n could not be downloaded; run the installer again."; [ "$f" = "$FONTS/$n" ] || install -m644 "$f" "$FONTS/$n"; done
    fc-cache -f "$HOME/.local/share/fonts"
    cursor_theme
    python_colours "$D/ubuntu/packages/python.txt" || die "the Python colour library could not be installed; run the installer again."
fi
if [ "${C[plugins]}" = yes ]; then say "Building the Hyprland plugins"; build_plugins; elif [ $dry = 0 ]; then drop_plugins; fi
if [ $dry = 0 ]; then
    say "Wallpaper and colours"; first_colours 9<&-      # what goes on in the background must not hold the lock
    [ "${C[wallpapers]}" = no ] || setup_wallpapers
    gtk_look 9<&-
    gtk3_colours 9<&-
    for f in mimeinfo intent; do f="$HOME/.local/share/applications/$f.cache"; [ -e "$f" ] || own "$f"; done
    update-desktop-database -q "$HOME/.local/share/applications" 2>/dev/null || true    # else a sandboxed program finds no app for Word files, phone numbers ...
    systemctl --user daemon-reload 2>/dev/null || true
fi

# ------------------------------------------------------------------ login
say "Logging in"
login_keyring() { # greetd does not open the password store (gnome-keyring) by itself: without this, apps ask for the password again after every login
    local f=/etc/pam.d/greetd
    [ -e $f ] && ! grep -q pam_gnome_keyring $f || return 0
    sudo cp -a $f $f.before-nexusos && printf 'auth       optional     pam_gnome_keyring.so\nsession    optional     pam_gnome_keyring.so auto_start\n' | (umask 022; sudo tee -a $f >/dev/null)
}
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
    (umask 022; sudo mkdir -p /etc/systemd/system.conf.d && printf '[Manager]\nShowStatus=auto\n' | sudo tee /etc/systemd/system.conf.d/nexusos-quiet.conf >/dev/null)      # with a strict umask you could not see it, and uninstall would leave it
}
login_screen() {
    if [ -e /etc/greetd/config.toml ] && [ ! -e /etc/greetd/config.toml.before-nexusos ]; then sudo cp -a /etc/greetd/config.toml /etc/greetd/config.toml.before-nexusos || return 1; fi
    [ -e "$STATE/greetd-enabled" ] || systemctl get-default > "$STATE/default-target" 2>/dev/null || true
    touch "$STATE/greetd-enabled" "$STATE/greetd-unfinished"
    session_starter || return 1
    printf '[terminal]\nvt = 1\n\n[default_session]\ncommand = "tuigreet --time --remember --asterisks --greeting '\''Welcome. Type your name, press Enter, then your password.'\'' --cmd /usr/local/bin/nexus-start-desktop"\nuser = "greeter"\n' | (umask 022; sudo tee /etc/greetd/config.toml >/dev/null) \
        && sudo systemctl enable greetd && sudo systemctl set-default graphical.target && quiet_status && rm -f "$STATE/greetd-unfinished"
}
if [ $dry = 0 ] && [ -e "$STATE/greetd-enabled" ]; then login_keyring || echo "  greetd could not be told to open the password store"; fi
if [ $greetd = 0 ] && [ $ours = 1 ]; then echo "  The login screen greetd is set up: after you sign in, the desktop starts."
    [ $dry = 1 ] || starter_text | cmp -s - /usr/local/bin/nexus-start-desktop || session_starter || echo "  its start program could not be brought up to date; run the installer again"
elif [ $have_login = 1 ] && [ $greetd = 0 ]; then echo "  You already have a login screen: choose \"Hyprland\" there (not the uwsm-managed entry)."
elif [ $greetd = 0 ]; then echo "  There is no login screen. You can log in on a text console and run: start-hyprland"
elif [ $dry = 1 ]; then echo "  would set up the login screen greetd"
elif login_screen && login_keyring; then echo "  The login screen greetd starts at the next boot."
else echo "  The login screen could not be set up. Run the installer again; until then log in on a text console and run: start-hyprland"; fi
if [ $dry = 1 ]; then say "Dry run: nothing was changed"; exit 0; fi
say "Looking for missing parts"
[ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ] || echo "  Log out and in again to use the new version everywhere."
[ -d "/usr/lib/modules/$(uname -r)" ] || echo "  The update brought a new kernel: restart the computer before you log in."
if doctor; then say "Done. Your own settings go in ~/.config/nexusos/my. Uninstall: $D/install.sh uninstall"
else say "Installed, but the parts above are missing. Run the installer again, or: $D/install.sh doctor"; exit 2; fi
