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
one_only() { # two at a time would take each other's files for yours. The lock ends with the program; a second "exec" (update) takes it again
    exec 9< "$HOME"; flock -w 5 -E 75 9 || [ $? != 75 ] || die "the installer is already running, maybe in another window. Nothing was changed."      # some network drives know no locks
}
need_sudo() { # once, before the first change: a wrong password must not stop the work halfway
    command -v sudo >/dev/null || die "sudo is not installed. Nothing was changed."
    sudo -v || die "sudo did not accept you: only an administrator of this computer can install packages. Nothing was changed."
}
ask()  { local r; [ -t 0 ] || return 1; read -rp "$1 [y/N] " r; [[ $r =~ ^[Yy] ]]; }
os()   { ( . "${NEXUS_OS_RELEASE:-/etc/os-release}"; eval "echo \"\${$1:-}\"" ); }

other_folders() { # Hyprland and the shell follow these settings; the files are always put in the usual places
    local v p; for v in XDG_CONFIG_HOME:.config XDG_STATE_HOME:.local/state XDG_DATA_HOME:.local/share; do p=${v%%:*}; v=$HOME/${v#*:}
        [ -z "${!p:-}" ] || [ "$(realpath -m -- "${!p}")" = "$(realpath -m -- "$v")" ] || echo "  note: $p is set to ${!p}, but NexusOS goes into $v and is not found there. Take that setting out before you log in."; done
}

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
save_choices() { local k; for k in "${CHOICES[@]}"; do echo "$k=${C[$k]}"; done > "$STATE/choices"; }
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
made()   { local s; s=$(sha256sum "$1" 2>/dev/null) || return 0; grep -qxF -- "$s" "$STATE/made" 2>/dev/null || echo "$s" >> "$STATE/made"; }      # a picture as it was put there: uninstall takes out only that one
newdir() { local d=$1; while [ ! -e "$d" ]; do echo "$d" >> "$STATE/dirs"; d=$(dirname "$d"); done; mkdir -p "$1"; }
note_runtime() { # what the desktop writes while it runs: uninstall moves it to nexusos-removed-DATE
    local f; [ ! -e "$STATE/runtime" ] || return 0
    [ ! -e "$HOME/.config/kdeglobals" ] || cp -pL "$HOME/.config/kdeglobals" "$STATE/kdeglobals"      # KDE colours: ours are written into it
    for f in .local/share/nexus .local/state/{quickshell,nexus,nexus-perf,nexusos,spotlight} .config/kdeglobals .config/nexusos/{capture.json,spotlight.json,desktop-names,a11y-off,actions,ai} \
             .config/hypr/custom/displays-ui.lua; do [ -e "$HOME/$f" ] || echo "$f"; done > "$STATE/runtime.new"
    mv "$STATE/runtime.new" "$STATE/runtime"      # whole or not at all
}
fetch() { # NAME [INSTALLED]: download it if needed, print the path of the verified file; that is INSTALLED when it is this version already
    local n v s u f
    IFS=$'\t' read -r n v s u < <(cat "${DOWNLOADS[@]}" | awk -F'\t' -v n="$1" '$1 == n')
    f="$DL/$n-$v"
    if [ -n "${2:-}" ] && echo "$s  $2" | sha256sum -c --status >/dev/null 2>&1; then echo "$2"; return 0; fi
    if ! echo "$s  $f" | sha256sum -c --status >/dev/null 2>&1; then
        mkdir -p "$DL"; curl 9<&- -fsSL --proto '=https' --connect-timeout 15 --speed-limit 1000 --speed-time 60 --max-filesize 500M --retry 6 --retry-delay 3 --retry-all-errors -o "$f.part" "$u" >&2 || return 1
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
    [ "$dry" = 1 ] || { newdir "$PL"; own "$PL/.built-for"
        [ ! -s "$PL/.built-for" ] || for p in hyprbars snapdrag xdgminimize shakecursor; do own "$PL/lib$p.so"; done      # nexus-update writes it after it built all four
        own "$PL/.shakecursor-loading"; rm -f "$PL"/.{built-for,shakecursor-loading}; }
    for p in hyprbars snapdrag xdgminimize shakecursor; do
        if [ "$dry" = 1 ]; then echo "  would build $p"; continue; fi
        s="$HOME/src/nexus-hyprplugins/$p"; own "$s/$p.so"; rm -f "$s/$p.so"
        if ! mine "$PL/lib$p.so"; then echo "  ~/.local/lib/hypr/lib$p.so is yours: using that one"; continue; fi
        own "$PL/lib$p.so"      # also when it does not build now: nexus-update tries again
        if make -C "$s" -s >"$DL/$p.log" 2>&1; then install -m755 "$s/$p.so" "$PL/lib$p.so"; echo "  $p built"; built=$((built + 1))
        else echo "  $p did not build (log: $DL/$p.log): the desktop works without it"; fi
    done
    [ $built != 4 ] || "$HOME/.local/bin/nexus-pkg" version hyprland > "$PL/.built-for"      # nexus-update builds them again when this changes
}
cursor_theme() { # whole or not at all; without internet the one from before stays
    local f cur="$HOME/.local/share/icons/Bibata-Modern-Classic"
    [ ! -d /usr/share/icons/Bibata-Modern-Classic ] && mine "$cur" || return 0
    if ! f=$(fetch Bibata-Modern-Classic); then [ -d "$cur" ] || die "the cursor theme could not be downloaded; run the installer again."; echo "  the cursor theme is the one from before: a new one could not be downloaded"; return 0; fi
    own "$cur"; own "$cur.new"; rm -rf "$cur.new"; mkdir -p "$cur.new"
    tar -xJf "$f" -C "$cur.new" --no-same-owner; rm -rf "$cur"; mv "$cur.new/${cur##*/}" "$cur"; rm -rf "$cur.new"
}
drop_plugins() { # switched off: those of an earlier install must not be loaded
    local f; for f in "$PL"/{libhyprbars.so,libsnapdrag.so,libxdgminimize.so,libshakecursor.so,.built-for}; do if [ -e "$f" ] && mine "$f"; then rm -f "$f"; fi; done
}
chosen_wallpaper() { python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["background"]["wallpaperPath"])' "$HOME/.config/nexusos/config.json" 2>/dev/null || true; }
first_colours() { # wallpaper and colour files, only if there are none
    local g="$HOME/.local/state/quickshell/user/generated" s="$HOME/.config/quickshell/nexus"
    local w=$WALLPAPER chosen
    if [ ! -e "$w" ]; then
        w="$s/assets/images/default_wallpaper.png"
        if newdir "${WALLPAPER%/*}" 2>/dev/null; then own "$WALLPAPER"; own "$WALLPAPER.part"; install -m644 "$w" "$WALLPAPER.part"; mv "$WALLPAPER.part" "$WALLPAPER"; made "$WALLPAPER"
        else echo "  no pictures could be put in ${WALLPAPER%/*} (a link to a drive that is not there?); run the installer again when it can be used"; fi
    elif mine "$w" && cmp -s "$w" "$s/assets/images/default_wallpaper.png"; then made "$w"; fi
    [ ! "$g/colors.json" -nt "$STATE/colours-unfinished" ] || rm -f "$STATE/colours-unfinished"      # you chose a wallpaper since
    if [ -s "$g/material_colors.scss" ] && [ -s "$g/colors.json" ] && [ ! -e "$STATE/colours-unfinished" ]; then return 0; fi
    ! mine "$g" || own "$g"      # another desktop of the same family keeps its pictures there too
    mkdir -p "$g/wallpaper"
    if [ -s "$g/material_colors.scss" ]; then      # only a part is missing: from the picture that is in use, not the first one
        chosen=$(chosen_wallpaper); [ ! -f "$chosen" ] || w=$chosen
        echo "  the colours are made again, dark. Something else before? Choose it again in Settings > Wallpaper"
    fi
    # runs without a session: what talks to Hyprland or D-Bus is skipped and happens at the first theme change
    if ( export PATH="$HOME/.local/bin:$PATH"
         matugen -q --source-color-index 0 image "$w" --mode dark --type scheme-tonal-spot &&
         "$VENV/bin/python3" "$s/scripts/colors/generate_colors_material.py" --path "$w" --mode dark --scheme scheme-tonal-spot \
             --termscheme "$s/scripts/colors/terminal/scheme-base.json" --blend_bg_fg > "$g/material_colors.scss.new" && mv "$g/material_colors.scss.new" "$g/material_colors.scss" &&
         "$s/scripts/colors/applycolor.sh" >/dev/null 2>&1 &&
         python3 "$HOME/.config/nexusos/theme/nexus-qt.py" >/dev/null 2>&1 ); then rm -f "$STATE/colours-unfinished"; echo "  done"
    else : > "$STATE/colours-unfinished"; echo "  some colours could not be generated; choose a wallpaper in Settings after logging in"; fi
}
setup_wallpapers() { # the picture of each desktop setup; without internet the setups keep the wallpaper that is there
    local f sum to n=0 had=0 lost=0 dir="${WALLPAPER%/*}/nexusos"
    while IFS=$'\t' read -r f sum; do
        to="$dir/${f##*/}"
        if [ -e "$to" ] || [ -L "$to" ]; then had=$((had + 1))
            ! grep -qxF "$to" "$STATE/downloads" 2>/dev/null || [ "$(sha256sum < "$to")" != "$sum  -" ] || made "$to"      # of an earlier version, which did not write it down
            continue; fi
        newdir "$dir" 2>/dev/null || { lost=$((lost + 1)); continue; }
        own "$to"; own "$to.part"
        if curl 9<&- -fsL --proto '=https' --connect-timeout 10 --speed-limit 1000 --speed-time 60 --max-filesize 100M --retry 2 -o "$to.part" "$COLLECTION/$f" && echo "$sum  $to.part" | sha256sum -c --status >/dev/null 2>&1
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
    for kv in "gtk-theme='adw-gtk3-dark'" "icon-theme='NexusOS'" "cursor-theme='Bibata-Modern-Classic'" "font-name='Google Sans Flex Medium 11'" "color-scheme='prefer-dark'"; do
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
problems() { # what doctor finds besides missing parts; prints it, true = something was found
    local out v; out=$(python3 -I "$FILES" check "$HOME" "$STATE" 2>&1) || true
    v=$("$HOME/.local/bin/nexus-pkg" version hyprland 2>/dev/null) || v=""
    if [ -n "$v" ] && [ -s "$PL/.built-for" ] && [ "$(cat "$PL/.built-for")" != "$v" ]; then
        out+="${out:+$'\n'}the plugins (title bars, snapping) were built for Hyprland $(cat "$PL/.built-for"), $v is installed: run nexus-update"; fi
    if [ ! -e "$PL/.built-for" ]; then      # no mark: the last build was not complete, and what it could not replace is old
        for v in hyprbars snapdrag xdgminimize shakecursor ''; do [ -n "$v" ] && [ -e "$PL/lib$v.so" ] && mine "$PL/lib$v.so" || break; done
        [ -n "$v" ] || out+="${out:+$'\n'}not all plugins (title bars, snapping) could be built for this Hyprland: run nexus-update"
    fi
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
    run systemctl --user disable --now nexus-icons.path nexus-app-bars.path nexus-app-bars.service 2>/dev/null || true
    [ ! -x "$HOME/.local/bin/nexus-app-bars" ] || run "$HOME/.local/bin/nexus-app-bars" --undo 9<&- || true     # the title bar switches of your apps
    [ ! -x "$HOME/.local/bin/nexus-keep" ] || run "$HOME/.local/bin/nexus-keep" --off 9<&- || true
    if [ -s "$STATE/gsettings" ]; then while IFS=$'\t' read -r k v; do
        s=org.gnome.desktop.interface; [ "$k" = "${k#*/}" ] || s=${k%/*}
        if [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ]; then run gsettings set "$s" "${k#*/}" "$v" || true
        else echo "  no desktop session here; to put this setting back, run in one: gsettings set $s ${k#*/} \"$v\""; fi
    done < "$STATE/gsettings"; fi
    if [ -n "${DBUS_SESSION_BUS_ADDRESS:-}" ] && [ "$(gsettings get org.gnome.desktop.wm.preferences button-layout 2>/dev/null)" = "':minimize,maximize,close'" ]; then run gsettings reset org.gnome.desktop.wm.preferences button-layout || true; fi
    NEXUS_SAVED="$HOME/nexusos-removed-$(date +%Y%m%d-%H%M%S)"; export NEXUS_SAVED
    if [ -s "$STATE/downloads" ]; then while read -r f; do case "$f" in
        "$HOME"/Pictures/*) # a picture of yours with the same name is not taken out
            if [ ! -f "$f" ] || [ "$f" != "${f%.part}" ] || sha256sum "$f" | grep -qxFf - "$STATE/made" 2>/dev/null; then run rm -rf -- "$f"
            elif [ "$dry" = 1 ]; then echo "  would move ~/${f#"$HOME"/} to $NEXUS_SAVED"
            else mkdir -p "$NEXUS_SAVED/Pictures"; mv -- "$f" "$NEXUS_SAVED/Pictures/"; moved=1; fi ;;
        "$HOME"/*) run rm -rf -- "$f" ;; esac; done < "$STATE/downloads"; fi
    for f in "$HOME"/.local/share/icons/NexusOS/.{accent,build} "$HOME"/.local/share/icons/.nexus-icons.lock "$HOME"/.local/share/icons/NexusOS-{More,More2,Own,Qt}-{dark,light} \
             "$HOME"/.local/share/icons/NexusOS-{dark,light}-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f] \
             "$HOME"/.local/share/themes/.nexus-gtk3.lock "$HOME"/.local/share/themes/.nexus-gtk3-* "$HOME"/.local/share/themes/NexusOS-{dark,light}-[0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f]; do      # made by nexus-icons.py and nexus-gtk3.py, some for each wallpaper
        { [ ! -e "$f" ] && [ ! -L "$f" ]; } || run rm -rf -- "$f"; done
    for f in "$HOME"/.config/{quickshell/{nexus,spotlight,mission},nexusos} "$HOME"/.local/share/nautilus-python/extensions; do [ ! -d "$f" ] || run find "$f" -type d -name __pycache__ -prune -exec rm -rf {} +; done
    while read -r f; do
        [ -n "$f" ] && [ -e "$HOME/$f" ] || continue
        if [ "$dry" = 1 ]; then echo "  would move ~/$f to $NEXUS_SAVED"; continue; fi
        if [ -d "$HOME/$f" ]; then find "$HOME/$f" -depth -type d -empty -delete; [ -d "$HOME/$f" ] || continue; fi
        mkdir -p "$NEXUS_SAVED/${f%/*}"; mv -- "$HOME/$f" "$NEXUS_SAVED/$f"; moved=1
    done < <({ cat "$STATE/runtime" 2>/dev/null || true; echo .config/nexusos/setups; } | sort -u)      # setups: your own desktop setups
    [ $moved = 0 ] || echo "  what you made while using it (settings, notes, to-do list, chats) is now in $NEXUS_SAVED"
    if [ -L "$STATE/kdeglobals" ]; then run cp -a "$STATE/kdeglobals" "$HOME/.config/kdeglobals"      # of an earlier version
    elif [ -e "$STATE/kdeglobals" ]; then
        if [ "$dry" = 0 ] && [ -e "$HOME/.config/kdeglobals" ] && ! cmp -s "$STATE/kdeglobals" "$HOME/.config/kdeglobals"; then      # NexusOS writes into it, but so do you
            mkdir -p "$NEXUS_SAVED/.config"; cp -pL "$HOME/.config/kdeglobals" "$NEXUS_SAVED/.config/kdeglobals"
            echo "  the KDE colours and settings of now are in $NEXUS_SAVED/.config/kdeglobals"; fi
        [ -e "$HOME/.config/kdeglobals" ] || run rm -f "$HOME/.config/kdeglobals"      # a link to nothing
        run cp -p "$STATE/kdeglobals" "$HOME/.config/kdeglobals"
    fi
    python3 -I "$FILES" uninstall "$HOME" "$STATE" "${flag[@]}"
    run rm -rf -- "$DL"
    if [ "$dry" = 0 ]; then
        systemctl --user daemon-reload 2>/dev/null || true
        fc-cache -f "$HOME/.local/share/fonts" 2>/dev/null || true
        [ ! -e "$HOME/.local/share/applications/mimeinfo.cache" ] || update-desktop-database -q "$HOME/.local/share/applications" 2>/dev/null || true
    fi
}
