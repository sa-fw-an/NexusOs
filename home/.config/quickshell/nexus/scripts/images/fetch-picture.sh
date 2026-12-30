#!/bin/bash
# fetch-picture.sh URL FILE USER_AGENT [CURL OPTIONS...]: a picture from the web, kept as FILE. A whole one that is there already is used again.
# Prints what it is ("PNG image data, 800 x 600, ...") and exits 0 only when FILE is a whole picture; a cut download or a page that
# is no picture never becomes FILE. When it is stopped, the download stops too and nothing stays behind.
u=$1 f=$2 a=$3 t=$2.part.$$ p=; shift 3
picture() { [ -s "$1" ] && [[ $(file -b --mime-type -- "$1") == image/* ]]; }
get() { # a process of its own: when this script is killed (its window is gone) it ends the job and tidies up by itself
  local c=; trap 'kill $c 2>/dev/null; rm -f -- "$t"; exit 1' TERM INT HUP
  curl -sSL --globoff --proto =http,https --max-filesize 100M ${a:+-A "$a"} "$@" -o "$t" --url "$u" >/dev/null & c=$!
  wait $c && picture "$t" && mv -f -- "$t" "$f" || { rm -f -- "$t"; return 1; }
}
if ! picture "$f"; then
  trap 'kill $p 2>/dev/null; wait $p; exit 1' TERM INT HUP
  mkdir -p "$(dirname -- "$f")"
  get "$@" & p=$!
  wait $p || exit 1
fi
file -b -- "$f"
