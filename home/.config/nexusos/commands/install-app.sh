#!/bin/bash
# @title Install apps
# @icon download
# @mode terminal
# there was no way to install software from the shell (no Software / App Store). Pick packages from the
# system repositories with a fuzzy finder (Tab picks several), see each description, then install them.
# Adapted from Omarchy bin/omarchy-pkg-install (MIT, basecamp/omarchy).
P="$HOME/.local/bin/nexus-pkg"
echo "Type to search the $("$P" source) repositories. Tab picks several, Enter installs, Esc cancels."
pkgs=$("$P" search | fzf --multi --preview "'$P' info {1}" --preview-window 'down:65%:wrap' \
    --header 'Install apps' --color 'pointer:green,marker:green')
[ -n "$pkgs" ] || { echo "Nothing installed."; exit 0; }
echo "$pkgs" | xargs -o "$P" install
echo; echo "Done. New apps show up in Spotlight. Close this window when you're finished."
