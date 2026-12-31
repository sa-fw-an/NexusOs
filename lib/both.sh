# The parts of install.sh and ubuntu/install-ubuntu.sh that are the same. Read by them; does nothing by itself.
# shellcheck shell=bash disable=SC2034,SC2154
# They need: die, D, STATE, C, CHOICES, COLLECTION and GTK3 (the theme of GTK 3 apps).

# What is going on, for the one who waits: which of how many steps, and in a terminal how long the present part has been at work.
STEP=0 STEPS=0 TICK=
step() { STEP=$((STEP + 1)); say "$* (step $STEP of $STEPS)"; }
waiting() { # TEXT: one line that counts on, until waited
    [ -t 1 ] || return 0
    ( exec 9<&-; trap - EXIT; s=$SECONDS; while kill -0 $$ 2>/dev/null; do printf '\r  %s  %d:%02d\033[K' "$1" $(((SECONDS - s) / 60)) $(((SECONDS - s) % 60)); sleep 1; done ) & TICK=$!
}
waited() { [ -n "$TICK" ] || return 0; kill "$TICK" 2>/dev/null || true; wait "$TICK" 2>/dev/null || true; TICK=; printf '\r\033[K'; }

one_only() { # two at a time would take each other's files for yours. The lock ends with the program; a second "exec" (update) takes it again
    exec 9< "$HOME"; flock -w 5 -E 75 9 || [ $? != 75 ] || die "the installer is already running, maybe in another window. Nothing was changed."      # some network drives know no locks
}

need_sudo() { # once, before the first change: a wrong password must not stop the work halfway
    command -v sudo >/dev/null || die "sudo is not installed. Nothing was changed."
    sudo -v || die "sudo did not accept you: only an administrator of this computer can install packages. Nothing was changed."
}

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

newdir() { local d=$1; while [ ! -e "$d" ]; do echo "$d" >> "$STATE/dirs"; d=$(dirname "$d"); done; mkdir -p "$1"; }

mkstate() {
    local d=$STATE l=(); [ ! -d "$STATE" ] || return 0
    while [ ! -e "$d" ]; do l+=("$d"); d=$(dirname "$d"); done
    mkdir -p "$STATE"; printf '%s\n' "${l[@]}" >> "$STATE/dirs"
}

chosen_wallpaper() { python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["background"]["wallpaperPath"])' "$HOME/.config/nexusos/config.json" 2>/dev/null || true; }

setup_wallpapers() { # the picture of each desktop setup; without internet the setups keep the wallpaper that is there
    local f sum to n=0 had=0 lost=0 dir="$HOME/Pictures/Wallpapers/nexusos"
    while IFS=$'\t' read -r f sum; do
        to="$dir/${f##*/}"
        if [ -e "$to" ] || [ -L "$to" ]; then had=$((had + 1))
            ! grep -qxF "$to" "$STATE/downloads" 2>/dev/null || [ "$(sha256sum < "$to")" != "$sum  -" ] || made "$to"      # of an earlier version, which did not write it down
            continue; fi
        newdir "$dir" 2>/dev/null || { lost=$((lost + 1)); continue; }
        own "$to"; own "$to.part"
        waiting "downloading wallpaper $((n + had + lost + 1))"
        if curl 9<&- -fsL --proto '=https' --connect-timeout 10 --speed-limit 1000 --speed-time 60 --max-filesize 100M --retry 2 -o "$to.part" "$COLLECTION/$f" && echo "$sum  $to.part" | sha256sum -c --status >/dev/null 2>&1
        then waited; mv "$to.part" "$to"; made "$to"; n=$((n + 1)); else waited; rm -f "$to.part"; lost=$((lost + 1)); fi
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
    for kv in "gtk-theme='$GTK3'" "icon-theme='NexusOS'" "cursor-theme='Bibata-Modern-Classic'" "font-name='Google Sans Flex Medium 11'" "color-scheme='prefer-dark'"; do
        gsettings set org.gnome.desktop.interface "${kv%%=*}" "${kv#*=}" || true
    done
    rm -f "$STATE/gtk-look-off"
    echo "  GTK theme, icons and font set (they apply to GNOME too; uninstall puts the old ones back)"
}

# Starting or stopping the computer lists what it does only when something fails or takes long (systemd-system.conf: ShowStatus=auto)
quiet_status() {
    [ -e /etc/systemd/system.conf.d/nexusos-quiet.conf ] && return 0
    (umask 022; sudo mkdir -p /etc/systemd/system.conf.d && printf '[Manager]\nShowStatus=auto\n' | sudo tee /etc/systemd/system.conf.d/nexusos-quiet.conf >/dev/null)      # with a strict umask you could not see it, and uninstall would leave it
}

session_starter() { starter_text | (umask 022; sudo tee /usr/local/bin/nexus-start-desktop >/dev/null) && sudo chmod 755 /usr/local/bin/nexus-start-desktop; }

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
