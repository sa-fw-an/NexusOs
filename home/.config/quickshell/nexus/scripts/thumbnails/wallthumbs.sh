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
        --size|-s) size="$2"; shift 2 || exit 2 ;;
        --recursive|-r) recursive=1; shift ;;
        --progress) progress=1; shift ;;
        --directory|-d|--file|-f) targets+=("$2"); shift 2 || exit 2 ;;
        *) targets+=("$1"); shift ;;
    esac
done
case "$size" in normal) px=128 ;; large) px=256 ;; x-large) px=512 ;; xx-large) px=1024 ;; *) echo "bad size" >&2; exit 2 ;; esac
cache="${XDG_CACHE_HOME:-$HOME/.cache}/thumbnails/$size"
mkdir -p "$cache"
renice -n 19 $$ >/dev/null 2>&1; ionice -c 3 -p $$ >/dev/null 2>&1

depth=(-maxdepth 1); [ "$recursive" = 1 ] && depth=()
# List images that need a thumbnail: path, thumbnail, uri, mtime, each ended by a NUL (a file name may hold tabs and new lines)
mapfile -d '' -t todo < <(python3 - "$cache" "$recursive" "${targets[@]}" <<'PY'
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
        st = os.stat(p)
        mt = int(st.st_mtime)
        if os.path.exists(th) and os.path.getmtime(th) >= max(mt, int(st.st_ctime)):  # ctime: an older picture was moved over it
            continue
    except OSError:
        continue
    print(p, th, uri, mt, sep="\0", end="\0")
PY
)
total=$(( ${#todo[@]} / 4 ))
[ "$progress" = 1 ] && echo "PROGRESS 0/$total"
[ "$total" = 0 ] && exit 0

one() {
    local px=$1 p=$2 th=$3 uri=$4 mt=$5 tmp
    tmp="$th.$$.$RANDOM.tmp.png"
    trap 'rm -f "$tmp"; exit 1' TERM
    if vipsthumbnail "$p" --size "${px}x${px}" -o "$tmp" 2>/dev/null \
        || magick "-[0]" -auto-orient -thumbnail "${px}x${px}" "$tmp" 2>/dev/null < "$p"; then # by its input: "%20d" in a name with [0] is a number for magick
        # Freedesktop metadata (best effort), then publish atomically. magick fills in what follows a single %
        magick "$tmp" -set Thumb::URI "${uri//%/%%}" -set Thumb::MTime "$mt" "$tmp" 2>/dev/null
        mv -f "$tmp" "$th" && echo "FILE ${p//$'\n'/ }" # one line each: they are counted below
    else
        rm -f "$tmp"
    fi
}
export -f one
# 2 decoders at most: a thumbnail batch must not light up every core
jobs=$(( $(nproc) / 2 )); [ "$jobs" -gt 2 ] && jobs=2; [ "$jobs" -lt 1 ] && jobs=1
n=0 job=
# stopped (another folder was chosen): the decoders stop too. They are a process group of their own for that.
trap '[ -n "$job" ] && kill -- "-$job" 2>/dev/null; exit 143' TERM INT HUP
set -m
printf '%s\0' "${todo[@]}" | xargs -0 -n 4 -P "$jobs" bash -c 'one "$@"' _ "$px" | while read -r line; do
    n=$((n + 1))
    if [ "$progress" = 1 ]; then echo "$line"; echo "PROGRESS $n/$total"; fi
done &
job=$(jobs -p)
wait "$job" 2>/dev/null; wait
