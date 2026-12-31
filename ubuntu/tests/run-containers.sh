#!/bin/bash
# tests/run-containers.sh [26.04 26.10 27.04]: run install-in-container.sh in fresh Ubuntu containers (needs docker).
# One container at a time, with hard limits, and only while this computer has memory to spare.
# SRC=DIR: the NexusOS home folder to install from (default ../home). TEST=quick: only install, config check and shell loads. TEST=questions: only refusals and questions.
# The repository is a real git repository in the container, and the user, who is called ada, clones it as the README says.
# PLAIN=1: the user copies the folder instead, without git.
# Downloaded apt packages are kept in ~/.cache/nexus-ubuntu-tests/apt-RELEASE for the next run.
# KEEP=1 keeps the last container (nexus-test-RELEASE), stopped, to look around in it. LOGS=DIR keeps the logs.
set -u
D=$(dirname "$(dirname "$(readlink -f "$0")")"); rc=0; [ $# -gt 0 ] || set -- 26.04 26.10 27.04
SRC=${SRC:-$D/../home}; [ -d "$SRC/.config/hypr" ] || { echo "no NexusOS home folder at $SRC (set SRC=)" >&2; exit 1; }
LOGS=${LOGS:-$(mktemp -d)}; mkdir -p "$LOGS"
avail() { awk '/^MemAvailable/{print int($2/1024)}' /proc/meminfo; }
swapfree() { awk '/^SwapFree/{print int($2/1024)}' /proc/meminfo; }     # what is in swap stays there long after memory is free again
exec 9> "${XDG_CACHE_HOME:-$HOME/.cache}/nexus-container.lock"; echo "waiting for other container runs"; flock 9      # shared with the other tests
n="" w=""
cleanup() { [ -z "$w" ] || kill "$w" 2>/dev/null; w=""; [ -z "$n" ] || docker stop -t 2 "$n" >/dev/null 2>&1; [ -z "$n" ] || [ "${KEEP:-0}" = 1 ] || docker rm -f "$n" >/dev/null 2>&1; n=""; }
trap cleanup EXIT; trap 'exit 130' INT TERM HUP
for v in "$@"; do
    # with 8000 MB free, all that a container may take (4g) fits without swap
    until [ "$(avail)" -ge 8000 ] || { [ "$(avail)" -ge 5000 ] && [ "$(swapfree)" -ge 3000 ]; }; do echo "waiting: $(avail) MB available, $(swapfree) MB swap free"; sleep 60; done
    n=nexus-test-$v; docker rm -f "$n" >/dev/null 2>&1
    # SYS_NICE: Ubuntu's Hyprland has that file capability and does not start without it
    cache="${XDG_CACHE_HOME:-$HOME/.cache}/nexus-ubuntu-tests/apt-$v"; mkdir -p "$cache"
    docker run -d --name "$n" -v "$cache:/var/cache/apt/archives" --cap-add SYS_NICE --cpus 3 --cpu-shares 256 --memory 3g --memory-swap 4g "ubuntu:$v" sleep infinity >/dev/null || { rc=1; n=""; continue; }
    ( while sleep 3; do a=$(avail); if [ "$a" -lt 2000 ]; then echo "STOPPED: only $a MB available on this computer"; docker kill "$n"; exit; fi; done ) 9>&- &
    w=$!
    # the layout of the repository: home/, lib/, packages/ and ubuntu/ side by side
    docker exec "$n" sh -c "mkdir -p /n/home; touch /run/nexus-test-container"; tar -C "$D/.." --transform "s#^$(basename "$D")#ubuntu#" --exclude="$(basename "$D")/tree" --owner=0 --group=0 -cf - "$(basename "$D")" packages lib | docker exec -i "$n" tar -C /n -xf -
    grep -vE '^(#|$)' "$D/overlay/payload.txt" | tar -C "$SRC" --owner=0 --group=0 --mode='u+rwX,go+rX' -T - -cf - | docker exec -i "$n" tar -C /n/home -xf -
    docker exec -e DEBIAN_FRONTEND=noninteractive "$n" nice -n 19 bash -c 'rm -f /etc/apt/apt.conf.d/docker-clean; apt-get update -qq; apt-get install -qqy --no-install-recommends sudo ca-certificates python3 xvfb git locales; locale-gen de_DE.UTF-8; useradd -m -s /bin/bash ada; useradd -m bob
        echo "ada ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/ada; echo "Defaults env_keep += \"DEBIAN_FRONTEND\"" >> /etc/sudoers.d/ada
        git config --system --add safe.directory "*"; git config --system user.name t; git config --system user.email t@example.com; cd /n; git init -q -b main; git add -A; git commit -qm test' >/dev/null 2>&1
    echo "== Ubuntu $v"; docker exec -e DEBIAN_FRONTEND=noninteractive -e TEST="${TEST:-full}" -e KEEP="${KEEP:-0}" -e PLAIN="${PLAIN:-0}" -e LANG=de_DE.UTF-8 -u ada "$n" nice -n 19 bash -lc /n/ubuntu/tests/install-in-container.sh | tee "$LOGS/$v.log"; r=${PIPESTATUS[0]}
    grep -q '^PASS' "$LOGS/$v.log" || { echo "no check ran in the container"; r=1; }      # silence is not a pass
    [ $r = 0 ] || { rc=1; echo "Ubuntu $v: FAILED"; }
    docker cp -q "$n:/tmp" - > "$LOGS/$v-tmp.tar" 2>/dev/null
    cleanup
done
echo "logs: $LOGS"; exit $rc
