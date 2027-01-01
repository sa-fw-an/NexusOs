#!/bin/bash
# @title Uninstall apps
# @icon delete
# @mode terminal
# uninstall flow (GNOME app grid "Uninstall" / macOS drag to Trash). Lists the packages you installed
# yourself, with their description; the package manager shows exactly what goes and asks before removing anything.
# AppImages that were added to the apps are in the list, too; they go to the trash.
# Adapted from Omarchy bin/omarchy-pkg-remove (MIT, basecamp/omarchy).
P="$HOME/.local/bin/nexus-pkg"; A="$HOME/.local/bin/nexus-open"
echo "Type to search your installed apps. Tab picks several, Enter continues, Esc cancels."
pkgs=$({ "$A" apps | jq -r '.[].id + ".AppImage"'; "$P" installed; } | fzf --multi --preview "case {1} in *.AppImage) echo 'A program in one file that you added to your apps.' ;; *) '$P' installed-info {1} ;; esac" --preview-window 'down:65%:wrap' \
    --header 'Uninstall apps' --color 'pointer:red,marker:red')
[ -n "$pkgs" ] || { echo "Nothing removed."; exit 0; }
for a in $(grep '\.AppImage$' <<<"$pkgs"); do "$A" app remove "${a%.AppImage}"; done   # a window asks
pkgs=$(grep -v '\.AppImage$' <<<"$pkgs") && echo "$pkgs" | xargs -o "$P" remove
echo; echo "Close this window when you're finished."
