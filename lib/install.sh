# lib/install.sh: what an installer of NexusOS needs on any system. Sourced, not run.
# The caller sets: D (repository), DOWNLOADS (list files), dry, yes, and the arrays C (choices) and TXT (their texts).
# shellcheck shell=bash disable=SC2034,SC2154
STATE="${XDG_STATE_HOME:-$HOME/.local/state}/nexusos-installer"
DL="${XDG_CACHE_HOME:-$HOME/.cache}/nexusos-installer"
VENV="$HOME/.local/state/quickshell/.venv"
FONTS="$HOME/.local/share/fonts/nexusos"
WALLPAPER="$HOME/Pictures/Wallpapers/nexusos.png"
COLLECTION="${NEXUS_COLLECTION:-https://raw.githubusercontent.com/sa-fw-an/nexusos-wallpapers/main}"

say()  { printf '\n==> %s\n' "$*"; }
die()  { printf '\nStopped: %s\n' "$*" >&2; exit 1; }
run()  { if [ "$dry" = 1 ]; then printf '  would run: %s\n' "$*"; else "$@"; fi; }
need_sudo() { # once, before the first change: a wrong password must not stop the work halfway
    command -v sudo >/dev/null || die "sudo is not installed. Nothing was changed."
    sudo -v || die "sudo did not accept you: only an administrator of this computer can install packages. Nothing was changed."
}
ask()  { local r; [ -t 0 ] || return 1; read -rp "$1 [y/N] " r; [[ $r =~ ^[Yy] ]]; }
os()   { ( . "${NEXUS_OS_RELEASE:-/etc/os-release}"; eval "echo \"\${$1:-}\"" ); }

# ---- choices
read_choices() { # FILE [own]: lines "name=yes" or "name=no"; read as text, never executed. own: our notes, which another version may have written or a full disk cut off: what is unknown keeps its default
    local l k v
    while IFS= read -r l || [ -n "$l" ]; do
        l=${l%%#*}; l=${l//[[:space:]]/}; [ -n "$l" ] || continue
        k=${l%%=*} v=${l#*=}
        if [ "${2:-}" = own ]; then [ -n "$k" ] && [ -n "${C[$k]:-}" ] && [[ $v =~ ^(yes|no)$ ]] || continue; fi
        [ -n "$k" ] && [ -n "${C[$k]:-}" ] && [[ $v =~ ^(yes|no)$ ]] || die "$1: '$l' is not a known choice (name=yes or name=no)."
        C[$k]=$v
    done < "$1"
}
choose() { # NAME...: a menu to switch choices on and off
    local r n k i names=("$@")
    while :; do
        say "What do you want? Type a number to switch it, Enter to go on"
        i=0; for k in "${names[@]}"; do i=$((i + 1)); printf '  %s  [%s] %s\n' $i "$([ "${C[$k]}" = yes ] && echo x || echo ' ')" "${TXT[$k]}"; done
        read -rp "> " r || die "nothing was changed."
        [ -n "$r" ] || return 0
        for n in $r; do
            [[ $n =~ ^[1-9]$ ]] && [ "$n" -le ${#names[@]} ] || continue
            k=${names[n - 1]}; if [ "${C[$k]}" = yes ]; then C[$k]=no; else C[$k]=yes; fi
        done
    done
}

# ---- the installer's notes in STATE: what it made, so that uninstall takes away exactly that
mkstate() {
    local d=$STATE l=(); [ ! -d "$STATE" ] || return 0
    while [ ! -e "$d" ]; do l+=("$d"); d=$(dirname "$d"); done
    mkdir -p "$STATE"; printf '%s\n' "${l[@]}" >> "$STATE/dirs"
}
own()    { grep -qxF "$1" "$STATE/downloads" 2>/dev/null || echo "$1" >> "$STATE/downloads"; }
mine()   { { [ ! -e "$1" ] && [ ! -L "$1" ]; } || grep -qxF "$1" "$STATE/downloads" 2>/dev/null; }   # never replace yours
newdir() { local d=$1; while [ ! -e "$d" ]; do echo "$d" >> "$STATE/dirs"; d=$(dirname "$d"); done; mkdir -p "$1"; }
note_runtime() { # what the desktop writes while it runs: uninstall moves it to nexusos-removed-DATE
    local f; [ ! -e "$STATE/runtime" ] || return 0
    [ ! -e "$HOME/.config/kdeglobals" ] || cp -a "$HOME/.config/kdeglobals" "$STATE/kdeglobals"      # KDE colours: ours are written into it
    for f in .local/share/nexus .local/state/{quickshell,nexus,nexus-perf,nexusos,spotlight} .config/kdeglobals .config/nexusos/{capture.json,spotlight.json,desktop-names,a11y-off,actions,ai} \
             .config/hypr/custom/displays-ui.lua; do [ -e "$HOME/$f" ] || echo "$f"; done > "$STATE/runtime"
}
fetch() { # NAME: download it if needed, print the path of the verified file
    local n v s u f
    IFS=$'\t' read -r n v s u < <(cat "${DOWNLOADS[@]}" | awk -F'\t' -v n="$1" '$1 == n')
    f="$DL/$n-$v"
    if ! echo "$s  $f" | sha256sum -c --status >/dev/null 2>&1; then
        mkdir -p "$DL"; curl -fsSL --proto '=https' --connect-timeout 15 --speed-limit 1000 --speed-time 60 --max-filesize 500M --retry 6 --retry-delay 3 --retry-all-errors -o "$f.part" "$u" >&2 || return 1
        echo "$s  $f.part" | sha256sum -c --status >/dev/null 2>&1 || { rm -f "$f.part"; echo "  $n: wrong sha256, refused" >&2; return 1; }
        mv "$f.part" "$f"
    fi
    echo "$f"
}

# ---- steps that are the same everywhere
python_colours() { # REQUIREMENTS: the library that makes colours from the wallpaper, in its own environment
    # a new Python version (system update) leaves the old environment without a working library: make it again
    if [ -e "$VENV" ] && "$VENV/bin/python3" -c 'import materialyoucolor' 2>/dev/null; then return 0; fi
    mine "$VENV" || return 0
    own "$VENV"; rm -rf "$VENV"; python3 -m venv --system-site-packages "$VENV"
    "$VENV/bin/pip" install -q --disable-pip-version-check --no-deps --only-binary :all: --require-hashes -r "$1"
}
PL="$HOME/.local/lib/hypr"
build_plugins() { # the Hyprland plugins, for the installed Hyprland
    local p s built=0
    [ "$dry" = 1 ] || { newdir "$PL"; own "$PL/.built-for"; own "$PL/.shakecursor-loading"; rm -f "$PL"/.{built-for,shakecursor-loading}; }
    for p in hyprbars snapdrag xdgminimize shakecursor; do
        if [ "$dry" = 1 ]; then echo "  would build $p"; continue; fi
        s="$HOME/src/nexus-hyprplugins/$p"; own "$s/$p.so"; rm -f "$s/$p.so"
        if ! mine "$PL/lib$p.so"; then echo "  ~/.local/lib/hypr/lib$p.so is yours: using that one"
        elif make -C "$s" -s >"$DL/$p.log" 2>&1; then own "$PL/lib$p.so"; install -m755 "$s/$p.so" "$PL/lib$p.so"; echo "  $p built"; built=$((built + 1))
        else echo "  $p did not build (log: $DL/$p.log): the desktop works without it"; fi
    done
    [ $built != 4 ] || "$HOME/.local/bin/nexus-pkg" version hyprland > "$PL/.built-for"      # nexus-update builds them again when this changes
}
drop_plugins() { # switched off: those of an earlier install must not be loaded
    local f; for f in "$PL"/{libhyprbars.so,libsnapdrag.so,libxdgminimize.so,libshakecursor.so,.built-for}; do if [ -e "$f" ] && mine "$f"; then rm -f "$f"; fi; done
}
first_colours() { # wallpaper and colour files, only if there are none
    local g="$HOME/.local/state/quickshell/user/generated" s="$HOME/.config/quickshell/nexus"
    if [ ! -e "$WALLPAPER" ]; then newdir "${WALLPAPER%/*}"; own "$WALLPAPER"; install -m644 "$s/assets/images/default_wallpaper.png" "$WALLPAPER"; fi
    [ ! -s "$g/material_colors.scss" ] || return 0
    own "$g"; mkdir -p "$g/wallpaper"
    # runs without a session: what talks to Hyprland or D-Bus is skipped and happens at the first theme change
    if ( export PATH="$HOME/.local/bin:$PATH"
         matugen -q --source-color-index 0 image "$WALLPAPER" --mode dark --type scheme-tonal-spot &&
         "$VENV/bin/python3" "$s/scripts/colors/generate_colors_material.py" --path "$WALLPAPER" --mode dark --scheme scheme-tonal-spot \
             --termscheme "$s/scripts/colors/terminal/scheme-base.json" --blend_bg_fg > "$g/material_colors.scss" &&
         "$s/scripts/colors/applycolor.sh" >/dev/null 2>&1 &&
         python3 "$HOME/.config/nexusos/theme/nexus-qt.py" >/dev/null 2>&1 ); then echo "  done"
    else echo "  some colours could not be generated; choose a wallpaper in Settings after logging in"; fi
}
setup_wallpapers() { # the picture of each desktop setup; without internet the setups keep the wallpaper that is there
    local f sum to n=0 had=0 lost=0 dir="${WALLPAPER%/*}/nexusos"
    while IFS=$'\t' read -r f sum; do
        to="$dir/${f##*/}"
        if [ -e "$to" ] || [ -L "$to" ]; then had=$((had + 1)); continue; fi
        newdir "$dir"; own "$to"
        if curl -fsL --proto '=https' --connect-timeout 10 --speed-limit 1000 --speed-time 60 --max-filesize 100M --retry 2 -o "$to.part" "$COLLECTION/$f" && echo "$sum  $to.part" | sha256sum -c --status >/dev/null 2>&1
        then mv "$to.part" "$to"; n=$((n + 1)); else rm -f "$to.part"; lost=$((lost + 1)); fi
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
gtk_look() { # keep the old theme, icons, cursor and fonts of GTK apps for uninstall (NexusOS changes some with the wallpaper); set ours if chosen
    local s k kv old first=0
    [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] || return 0
    if [ ! -e "$STATE/gsettings" ]; then
        first=1
        for k in gtk-theme icon-theme cursor-theme font-name color-scheme accent-color document-font-name monospace-font-name org.gnome.desktop.wm.preferences/titlebar-font; do
            s=org.gnome.desktop.interface; [ "$k" = "${k#*/}" ] || s=${k%/*}
            old=$(gsettings get "$s" "${k#*/}" 2>/dev/null) || continue
            printf '%s\t%s\n' "$k" "$old" >> "$STATE/gsettings"
        done
    fi
    if [ "${C[gtk_look]}" = no ]; then [ $first = 0 ] || : > "$STATE/gtk-look-off"; return 0; fi
    [ $first = 1 ] || [ -e "$STATE/gtk-look-off" ] || return 0
    rm -f "$STATE/gtk-look-off"
    for kv in "gtk-theme='adw-gtk3-dark'" "icon-theme='NexusOS'" "cursor-theme='Bibata-Modern-Classic'" "font-name='Google Sans Flex Medium 11'" "color-scheme='prefer-dark'"; do
        gsettings set org.gnome.desktop.interface "${kv%%=*}" "${kv#*=}" || true
    done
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
problems() { # what doctor finds besides missing parts; prints it, true = something was found
    local out v; out=$(python3 -I "$FILES" check "$HOME" "$STATE" 2>&1) || true
    v=$("$HOME/.local/bin/nexus-pkg" version hyprland 2>/dev/null) || v=""
    if [ -n "$v" ] && [ -s "$PL/.built-for" ] && [ "$(cat "$PL/.built-for")" != "$v" ]; then
        out+="${out:+$'\n'}the plugins (title bars, snapping) were built for Hyprland $(cat "$PL/.built-for"), $v is installed: run nexus-update"; fi
    [ -n "$out" ] || return 1
    printf '%s\n' "$out" | sed 's/^/  problem: /'
}
plugin_sources() { (cd "$HOME/src/nexus-hyprplugins" 2>/dev/null && find . -type f ! -name '*.so' ! -name '*.o' -exec sha256sum {} + | sort) || true; }
go_back() { # the files of the version before the last update; no download, no packages
    local flag=() was
    [ -d "$STATE" ] || die "NexusOS is not installed here ($STATE is missing)."
    [ "$dry" = 0 ] || flag=(--dry-run)
    say "Going back to the version before the last update"
    was=$(plugin_sources)
    python3 -I "$FILES" back "$HOME" "$STATE" "${flag[@]}" || exit 1
    [ "$dry" = 0 ] || { say "Dry run: nothing was changed"; return 0; }
    if [ "${C[plugins]}" = yes ] && [ "$was" != "$(plugin_sources)" ]; then mkdir -p "$DL"; say "Building the Hyprland plugins"; build_plugins; fi
    systemctl --user daemon-reload 2>/dev/null || true
    say "Done. Log out and in again. The same command brings the newer version back, and so does the next update."
}
remove_files() { # everything in the home folder; NEXUS_SAVED is where your own things go
    local s k v f moved=0 flag=()
    [ "$dry" = 0 ] || flag=(--dry-run)
    run systemctl --user stop nexus-qs-watchdog.service nexus-qs-keeper.service nexus-drive-automount.service nexus-qs-logclean.timer 2>/dev/null || true
    run systemctl --user disable --now nexus-icons.path 2>/dev/null || true
    [ ! -x "$HOME/.local/bin/nexus-keep" ] || run "$HOME/.local/bin/nexus-keep" --off || true
    if [ -s "$STATE/gsettings" ]; then while IFS=$'\t' read -r k v; do
        s=org.gnome.desktop.interface; [ "$k" = "${k#*/}" ] || s=${k%/*}
        if [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then run gsettings set "$s" "${k#*/}" "$v" || true
        else echo "  no desktop session here; to put this setting back, run in one: gsettings set $s ${k#*/} \"$v\""; fi
    done < "$STATE/gsettings"; fi
    if [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] && [ "$(gsettings get org.gnome.desktop.wm.preferences button-layout 2>/dev/null)" = "':minimize,maximize,close'" ]; then run gsettings reset org.gnome.desktop.wm.preferences button-layout || true; fi
    if [ -s "$STATE/downloads" ]; then while read -r f; do case "$f" in "$HOME"/*) run rm -rf -- "$f" ;; esac; done < "$STATE/downloads"; fi
    for f in "$HOME"/.local/share/icons/NexusOS/.{accent,build} "$HOME"/.local/share/icons/.nexus-icons.lock "$HOME"/.local/share/icons/NexusOS-{More,More2,Own,Qt}-{dark,light} \
             "$HOME"/.local/share/icons/NexusOS-{dark,light}-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f] \
             "$HOME"/.local/share/themes/.nexus-gtk3.lock "$HOME"/.local/share/themes/.nexus-gtk3-* "$HOME"/.local/share/themes/NexusOS-{dark,light}-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]; do      # made by nexus-icons.py and nexus-gtk3.py, some for each wallpaper
        { [ ! -e "$f" ] && [ ! -L "$f" ]; } || run rm -rf -- "$f"; done
    for f in "$HOME"/.config/{quickshell/{nexus,spotlight,mission},nexusos} "$HOME"/.local/share/nautilus-python/extensions; do [ ! -d "$f" ] || run find "$f" -type d -name __pycache__ -prune -exec rm -rf {} +; done
    NEXUS_SAVED="$HOME/nexusos-removed-$(date +%Y%m%d-%H%M%S)"; export NEXUS_SAVED
    if [ -s "$STATE/runtime" ]; then while read -r f; do
        [ -n "$f" ] && [ -e "$HOME/$f" ] || continue
        if [ "$dry" = 1 ]; then echo "  would move ~/$f to $NEXUS_SAVED"; continue; fi
        if [ -d "$HOME/$f" ]; then find "$HOME/$f" -depth -type d -empty -delete; [ -d "$HOME/$f" ] || continue; fi
        mkdir -p "$NEXUS_SAVED/${f%/*}"; mv -- "$HOME/$f" "$NEXUS_SAVED/$f"; moved=1
    done < "$STATE/runtime"; fi
    [ $moved = 0 ] || echo "  what you made while using it (settings, notes, to-do list, chats) is now in $NEXUS_SAVED"
    [ ! -e "$STATE/kdeglobals" ] || run cp -a "$STATE/kdeglobals" "$HOME/.config/kdeglobals"
    python3 -I "$FILES" uninstall "$HOME" "$STATE" "${flag[@]}"
    run rm -rf -- "$DL"
    if [ "$dry" = 0 ]; then
        systemctl --user daemon-reload 2>/dev/null || true
        fc-cache -f "$HOME/.local/share/fonts" 2>/dev/null || true
        [ ! -e "$HOME/.local/share/applications/mimeinfo.cache" ] || update-desktop-database -q "$HOME/.local/share/applications" 2>/dev/null || true
    fi
}
