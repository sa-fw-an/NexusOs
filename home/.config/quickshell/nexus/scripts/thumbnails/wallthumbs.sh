#!/usr/bin/env bash
# fast, low-priority Freedesktop thumbnails for wallpapers (read by the wallpaper selector).
#   wallthumbs.sh [--size normal|large|x-large|xx-large] [--recursive] [--progress] <dir|file>...
# Thumbnails go to ~/.cache/thumbnails/<size>/<md5(file URI)>.png (Freedesktop spec, with Thumb::URI/MTime).
# Uses vipsthumbnail (shrink-on-load: ~20x faster than a full ImageMagick decode), niced, a few in parallel.
# A thumbnail is (re)made when missing or older than its image. --progress prints "PROGRESS n/total" and
# "FILE <path>" lines for the shell.
size=large recursive=0 progress=0 targets=()
while [ $# -gt 0 ]; do
    case "$1" in
        --size|-s) size="$2"; shift 2 ;;
        --recursive|-r) recursive=1; shift ;;
        --progress) progress=1; shift ;;
        --directory|-d|--file|-f) targets+=("$2"); shift 2 ;;
        *) targets+=("$1"); shift ;;
    esac
done
case "$size" in normal) px=128 ;; large) px=256 ;; x-large) px=512 ;; xx-large) px=1024 ;; *) echo "bad size" >&2; exit 2 ;; esac
cache="${XDG_CACHE_HOME:-$HOME/.cache}/thumbnails/$size"
mkdir -p "$cache"
renice -n 19 $$ >/dev/null 2>&1; ionice -c 3 -p $$ >/dev/null 2>&1

depth=(-maxdepth 1); [ "$recursive" = 1 ] && depth=()
# List images that need a thumbnail: "<path>\t<thumb>\t<uri>\t<mtime>"
todo=$(python3 - "$cache" "$recursive" "${targets[@]}" <<'PY'
import os, sys, hashlib, urllib.parse
cache, rec, targets = sys.argv[1], sys.argv[2] == "1", sys.argv[3:]
exts = {"jpg", "jpeg", "png", "webp", "avif", "bmp", "svg"}
def files():
    for t in targets:
        t = os.path.abspath(os.path.expanduser(t))
        if os.path.isfile(t):
            yield t
        elif os.path.isdir(t):
            for d, dirs, fs in os.walk(t, followlinks=True):  # like the grid's `find -L`; the depth ends link loops
                deep = os.path.relpath(d, t).count(os.sep) + (d != t)
                dirs[:] = [x for x in dirs if not x.startswith(".")] if rec and deep < 3 else []
                for f in fs:
                    if f.rsplit(".", 1)[-1].lower() in exts:
                        yield os.path.join(d, f)
for p in files():
    try:
        p.encode()
    except UnicodeEncodeError:  # the name is not UTF-8: the shell cannot open it either
        continue
    uri = "file://" + urllib.parse.quote(p, safe="/!'()*~")  # same as encodeURIComponent per path part
    th = os.path.join(cache, hashlib.md5(uri.encode()).hexdigest() + ".png")
    try:
        mt = int(os.path.getmtime(p))
        if os.path.exists(th) and os.path.getmtime(th) >= mt:
            continue
    except OSError:
        continue
    print(f"{p}\t{th}\t{uri}\t{mt}")
PY
)
total=$(printf '%s' "$todo" | grep -c .)
[ "$progress" = 1 ] && echo "PROGRESS 0/$total"
[ "$total" = 0 ] && exit 0

one() {
    IFS=$'\t' read -r p th uri mt <<<"$1"
    tmp="$th.$$.$RANDOM.tmp.png"
    if vipsthumbnail "$p" --size "${2}x${2}" -o "$tmp" 2>/dev/null \
        || magick "${p}[0]" -thumbnail "${2}x${2}" "$tmp" 2>/dev/null; then
        # Freedesktop metadata (best effort), then publish atomically
        magick "$tmp" -set Thumb::URI "$uri" -set Thumb::MTime "$mt" "$tmp" 2>/dev/null
        mv -f "$tmp" "$th" && echo "FILE $p"
    else
        rm -f "$tmp"
    fi
}
export -f one
# 2 decoders at most: a thumbnail batch must not light up every core
jobs=$(( $(nproc) / 2 )); [ "$jobs" -gt 2 ] && jobs=2; [ "$jobs" -lt 1 ] && jobs=1
n=0
printf '%s\n' "$todo" | xargs -d '\n' -P "$jobs" -I{} bash -c 'one "$1" "$2"' _ {} "$px" | while read -r line; do
    n=$((n + 1))
    if [ "$progress" = 1 ]; then echo "$line"; echo "PROGRESS $n/$total"; fi
done
