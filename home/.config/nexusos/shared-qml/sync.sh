#!/bin/bash
# One source for the design tokens and motion types of the shells that can't import nexus (spotlight, and mission with snap in it).
#   sync.sh           copy Tokens.qml, Anim.qml and CAnim.qml from here to each shell
#   sync.sh --check   only say which copies differ (exit 1)
S=$(dirname "$(readlink -f "$0")"); Q=${XDG_CONFIG_HOME:-$HOME/.config}/quickshell; bad=0
for d in spotlight mission; do for f in Tokens.qml Anim.qml CAnim.qml; do
  cmp -s "$S/$f" "$Q/$d/$f" && continue
  if [ "$1" = --check ]; then echo "differs: $d/$f"; bad=1; else cp "$S/$f" "$Q/$d/$f.new" && mv "$Q/$d/$f.new" "$Q/$d/$f" && echo "updated $d/$f"; fi
done; done; exit $bad
