#!/bin/bash
# @title Uninstall apps
# @icon delete
# @mode terminal
# uninstall flow (GNOME app grid "Uninstall" / macOS drag to Trash). Lists the packages you installed
# yourself, with their description; the package manager shows exactly what goes and asks before removing anything.
# Adapted from Omarchy bin/omarchy-pkg-remove (MIT, basecamp/omarchy).
P="$HOME/.local/bin/nexus-pkg"
echo "Type to search your installed apps. Tab picks several, Enter continues, Esc cancels."
pkgs=$("$P" installed | fzf --multi --preview "'$P' installed-info {1}" --preview-window 'down:65%:wrap' \
    --header 'Uninstall apps' --color 'pointer:red,marker:red')
[ -n "$pkgs" ] || { echo "Nothing removed."; exit 0; }
echo "$pkgs" | xargs -o "$P" remove
echo; echo "Close this window when you're finished."
