#!/bin/bash
# tests/run-containers.sh [26.04 26.10 27.04]: run install-in-container.sh in fresh Ubuntu containers (needs docker).
# One container at a time, with hard limits, and only while this computer has memory to spare.
# SRC=DIR: the NexusOS home folder to install from (default ../home). TEST=quick: only install, config check and shell loads.
# KEEP=1 keeps the last container (nexus-test-RELEASE), stopped, to look around in it. LOGS=DIR keeps the logs.
set -u
D=$(cd "$(dirname "$0")/.." && pwd); rc=0; [ $# -gt 0 ] || set -- 26.04 26.10 27.04
SRC=${SRC:-$D/../home}; [ -d "$SRC/.config/hypr" ] || { echo "no NexusOS home folder at $SRC (set SRC=)" >&2; exit 1; }
LOGS=${LOGS:-$(mktemp -d)}; mkdir -p "$LOGS"
avail() { awk '/^MemAvailable/{print int($2/1024)}' /proc/meminfo; }
swapused() { awk '/^SwapTotal/{t=$2} /^SwapFree/{f=$2} END{print int((t-f)/1024)}' /proc/meminfo; }
exec 9> "/tmp/nexus-run-containers.lock"; flock -n 9 || { echo "another run is active" >&2; exit 1; }
n="" w=""
cleanup() { [ -z "$w" ] || kill "$w" 2>/dev/null; w=""; [ -z "$n" ] || docker stop -t 2 "$n" >/dev/null 2>&1; [ -z "$n" ] || [ "${KEEP:-0}" = 1 ] || docker rm -f "$n" >/dev/null 2>&1; n=""; }
trap cleanup EXIT; trap 'exit 130' INT TERM HUP
for v in "$@"; do
    until [ "$(avail)" -ge 5000 ] && [ "$(swapused)" -lt 1000 ]; do echo "waiting: $(avail) MB available, $(swapused) MB swap used"; sleep 60; done
    n=nexus-test-$v; docker rm -f "$n" >/dev/null 2>&1
    # SYS_NICE: Ubuntu's Hyprland has that file capability and does not start without it
    docker run -d --name "$n" --cap-add SYS_NICE --cpus 3 --cpu-shares 256 --memory 3g --memory-swap 4g "ubuntu:$v" sleep infinity >/dev/null || { rc=1; n=""; continue; }
    ( while sleep 3; do a=$(avail); if [ "$a" -lt 2000 ]; then echo "STOPPED: only $a MB available on this computer"; docker kill "$n"; exit; fi; done ) 9>&- &
    w=$!
    # the layout of the repository: home/ and ubuntu/ side by side, owned by root (the installer must not write there)
    docker exec "$n" mkdir -p /n/home; tar -C "$D/.." --transform "s#^$(basename "$D")#ubuntu#" --exclude="$(basename "$D")/tree" --owner=0 --group=0 -cf - "$(basename "$D")" | docker exec -i "$n" tar -C /n -xf -
    grep -vE '^(#|$)' "$D/overlay/payload.txt" | tar -C "$SRC" --owner=0 --group=0 --mode='u+rwX,go+rX' -T - -cf - | docker exec -i "$n" tar -C /n/home -xf -
    docker exec -e DEBIAN_FRONTEND=noninteractive "$n" nice -n 19 bash -c 'apt-get update -qq; apt-get install -qqy --no-install-recommends sudo ca-certificates python3 xvfb; useradd -m -s /bin/bash u
        echo "u ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/u; echo "Defaults env_keep += \"DEBIAN_FRONTEND\"" >> /etc/sudoers.d/u' >/dev/null 2>&1
    echo "== Ubuntu $v"; docker exec -e DEBIAN_FRONTEND=noninteractive -e TEST="${TEST:-full}" -u u "$n" nice -n 19 bash -lc /n/ubuntu/tests/install-in-container.sh || { rc=1; echo "Ubuntu $v: FAILED"; }
    docker cp -q "$n:/tmp" - > "$LOGS/$v-tmp.tar" 2>/dev/null
    cleanup
done
echo "logs: $LOGS"; exit $rc
