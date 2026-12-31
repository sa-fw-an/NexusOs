#!/bin/bash
# The shells can't import each other's files, so some files exist more than once. One of them is the source, the others are copies.
#   sync.sh           copy every source over its copies
#   sync.sh --check   only say which copies differ (writes nothing; exit 1 = one differs, or a file is missing)
# Edit the source only: Tokens.qml, Anim.qml, CAnim.qml, ThemeIcons.qml in this folder; Rank.js, store/ and widgets/Window*.qml in nexus/modules/common.
S=$(dirname "$(readlink -f "$0")"); Q=${XDG_CONFIG_HOME:-$HOME/.config}/quickshell; N=$Q/nexus/modules/common; bad=0
one() { # SOURCE COPY (below quickshell/)
  [ -f "$1" ] || { echo "differs: $2 (its source is missing: $1)"; bad=1; return; }
  cmp -s "$1" "$Q/$2" && return
  if [ "$check" = 1 ]; then echo "differs: $2$([ -f "$Q/$2" ] || echo " (missing)")"; bad=1; return; fi
  mkdir -p "$Q/${2%/*}" && cp "$1" "$Q/$2.new" && mv "$Q/$2.new" "$Q/$2" && echo "updated $2" || { echo "failed: $2"; bad=1; }
}
case "${1:-}" in "") check=0;; --check) check=1;; *) echo "usage: sync.sh [--check]" >&2; exit 2;; esac
for to in {spotlight,mission}/{Tokens,Anim,CAnim}.qml {spotlight,mission,nexus/modules/common}/themeicons/ThemeIcons.qml; do one "$S/${to##*/}" "$to"; done
one "$N/search/Rank.js" spotlight/Rank.js
for f in SafeFile.qml StoreFlush.qml store.js; do one "$N/store/$f" "spotlight/store/$f"; done
for f in WindowShot.qml WindowClosings.qml; do one "$N/widgets/$f" "mission/$f"; done
exit $bad
