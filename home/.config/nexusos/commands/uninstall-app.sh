#!/bin/bash
# @title Uninstall apps
# @icon delete
# @mode terminal
# uninstall flow (GNOME app grid "Uninstall" / macOS drag to Trash). Lists the packages you installed
# yourself, with their description; pacman shows exactly what goes and asks before removing anything.
# Adapted from Omarchy bin/omarchy-pkg-remove (MIT, basecamp/omarchy).
echo "Type to search your installed apps. Tab picks several, Enter continues, Esc cancels."
pkgs=$(pacman -Qqe | fzf --multi --preview 'pacman -Qi {1}' --preview-window 'down:65%:wrap' \
    --header 'Uninstall apps' --color 'pointer:red,marker:red')
[ -n "$pkgs" ] || { echo "Nothing removed."; exit 0; }
echo "$pkgs" | xargs -o sudo pacman -Rns
echo; echo "Close this window when you're finished."
