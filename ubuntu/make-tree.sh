#!/bin/bash
# make-tree.sh [SOURCE_HOME [OUTPUT]]: build what the installer copies, from the repository's home/.
#   allowlist (overlay/payload.txt) -> overlay/ubuntu_overlay.py -> privacy check
# SOURCE_HOME is ../home by default, OUTPUT is tree/. The installer runs this itself. After a change in home/, run it before
# committing: it stops if an edit no longer fits, or if a path in the allowlist is missing.
set -euo pipefail
D=$(dirname "$(readlink -f "$0")"); SRC=$(realpath -e -- "${1:-$D/../home}"); OUT=${2:-$D/tree}
# OUTPUT is replaced as a whole: only a new or empty folder, or one that this script made before (it leaves a note next to it)
OUT=$(realpath -m -- "$OUT"); NOTE="$OUT.by-make-tree"
cd "$D"      # find fails in a folder it may not read
if [ -L "$OUT" ] || { [ -e "$OUT" ] && [ "$OUT" != "$D/tree" ] && [ ! -e "$NOTE" ] && [ -n "$(ls -A -- "$OUT" 2>&1)" ]; }; then echo "make-tree: $OUT is there already and was not made by this script. Nothing was changed." >&2; exit 1; fi
case "$(realpath -m -- "$HOME")/" in "$OUT"/*) echo "make-tree: $OUT is or holds your home folder. Nothing was changed." >&2; exit 1 ;; esac
mkdir -p "${OUT%/*}"; NEW=$(mktemp -d "$OUT.XXXXXX"); trap 'rm -rf "$NEW"' EXIT
mapfile -t P < <(grep -vE '^(#|$)' "$D/overlay/payload.txt")
# parts NexusOS also works without: they may be missing
maybe=" .config/nexusos/config.json .config/nexusos/WHATS-NEW.md .config/nexusos/keep.tmux.conf .local/bin/nexus-keep "
have=() gone=(); for p in "${P[@]}"; do if [ -e "$SRC/$p" ]; then have+=("$p"); elif [[ $maybe != *" $p "* ]]; then gone+=("$p"); fi; done
[ ${#gone[@]} = 0 ] || { echo "make-tree: not in $SRC: ${gone[*]}" >&2; exit 1; }
tar -C "$SRC" -c --exclude='*.bak*' --exclude='*.pre-*' --exclude='*.next' --exclude='*.so' --exclude='*.o' --exclude=__pycache__ --exclude=.git \
    --exclude=backup-original --exclude=hyprbars-csd --exclude='icons.v*' --exclude=revert.sh --exclude=bookmarks --exclude=fish_variables \
    --exclude='mpvpaper_thumbnails' --exclude=clip-pins.json -- "${have[@]}" | tar -C "$NEW" -x --no-same-owner
python3 -I "$D/overlay/ubuntu_overlay.py" "$NEW"
cat "$D/overlay/credits.md" >> "$NEW/.config/nexusos/CREDITS.md"
install -m755 "$D/overlay/nexus-build-quickshell" "$NEW/.local/bin/"
install -Dm644 "$D/overlay/my-README.txt" "$NEW/.config/nexusos/my/README.txt"
# default apps for folders, pictures and text; in this place the ones you choose yourself come first
install -Dm644 "$D/../packages/neutral/.config/mimeapps.list" "$NEW/.local/share/applications/hyprland-mimeapps.list"
chmod -R u+rwX,go+rX,go-w "$NEW"      # the same modes a git clone gives
# nothing of one person's computer may be left: home paths, private addresses, keys
bad=0; none() { local rc=0; "$@" >&2 || rc=$?; [ $rc = 1 ] || bad=1; }      # 0: found, 2: could not be read, which is not "nothing there"
links=$(find "$NEW" -lname '*/home/*'); [ -z "$links" ] || { printf '%s\n' "$links" >&2; bad=1; }
none grep -rnIE --exclude='*.svg' '/home/[a-z][a-z0-9_-]*/[.A-Z]|192\.168\.[0-9]' "$NEW"
none grep -rnIE 'sk-(proj|or|ant)-[A-Za-z0-9_-]{20,}|gh[pousr]_[A-Za-z0-9]{20,}|gsk_[A-Za-z0-9]{20,}|AIza[0-9A-Za-z_-]{30,}|BEGIN [A-Z ]*PRIVATE KEY' "$NEW"
if [ $bad = 1 ]; then
    echo "make-tree: personal data in the tree (lines above); nothing was replaced" >&2; exit 1
fi
rm -rf "$OUT"; mv "$NEW" "$OUT"; : > "$NOTE"
echo "built from $SRC: $(find "$OUT" -type f | wc -l) files, $(du -sh "$OUT" | cut -f1)"
