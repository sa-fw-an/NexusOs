#!/bin/bash
# Theme, icons, cursor, font and dark mode of GTK apps when the installer had no session to set them in (arch-chroot, su).
# At the first login only. The old values go where the installer's gtk_look puts them, so uninstall sets them again.
S="${XDG_STATE_HOME:-$HOME/.local/state}/nexusos-installer"; I=org.gnome.desktop.interface
[ -d "$S" ] && [ ! -s "$S/gsettings" ] && ! grep -qx gtk_look=no "$S/choices" 2>/dev/null || exit 0
for k in gtk-theme icon-theme cursor-theme font-name color-scheme accent-color document-font-name monospace-font-name org.gnome.desktop.wm.preferences/titlebar-font; do
    s=$I; [ "$k" = "${k#*/}" ] || s=${k%/*}
    old=$(gsettings get "$s" "${k#*/}" 2>/dev/null) || continue
    printf '%s\t%s\n' "$k" "$old"
done > "$S/gsettings.new"
[ -s "$S/gsettings.new" ] && mv "$S/gsettings.new" "$S/gsettings" || exit 1
for kv in "icon-theme='NexusOS'" "cursor-theme='Bibata-Modern-Classic'" "font-name='Google Sans Flex Medium 11'" "color-scheme='prefer-dark'"; do
    gsettings set $I "${kv%%=*}" "${kv#*=}"
done
