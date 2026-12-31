#!/bin/bash
# tests/arch-container.sh: run arch-in-container.sh in a fresh Arch container (needs docker), as a user called "ada".
# It tests the files as they are in this folder, committed or not. KEEP=1 keeps the container (nexus-test-arch). LOGS=DIR keeps the logs.
set -u
D=$(dirname "$(dirname "$(readlink -f "$0")")"); n=nexus-test-arch; LOGS=${LOGS:-$(mktemp -d)}; mkdir -p "$LOGS"
exec 9> "${XDG_CACHE_HOME:-$HOME/.cache}/nexus-container.lock"; echo "waiting for the container lock"; flock 9
trap 'docker stop -t 2 $n >/dev/null 2>&1; [ "${KEEP:-0}" = 1 ] || docker rm -f $n >/dev/null 2>&1' EXIT; trap 'exit 130' INT TERM HUP
docker rm -f $n >/dev/null 2>&1
cache="${XDG_CACHE_HOME:-$HOME/.cache}/nexus-arch-tests"; mkdir -p "$cache"      # downloaded packages, for the next run
docker run -d --name $n -v "$cache:/var/cache/pacman/pkg" --cap-add SYS_NICE --cpus 3 --cpu-shares 256 --memory 3g --memory-swap 4g archlinux:latest sleep infinity >/dev/null || exit 1
docker exec $n sh -c 'mkdir /src; touch /run/nexus-test-container'; tar -C "$D" --exclude=.git --owner=0 --group=0 -cf - . | docker exec -i $n tar -C /src -xf -
docker exec $n bash -c 'rm -rf /var/cache/pacman/pkg/download-*; grep -q ^DisableSandbox /etc/pacman.conf || sed -i "s/^\[options\]/[options]\nDisableSandbox/" /etc/pacman.conf
    pacman -Syu --noconfirm --needed git sudo diffutils python xorg-server-xvfb && useradd -m ada && echo "ada ALL=(ALL) NOPASSWD:ALL" > /etc/sudoers.d/ada &&
    cd /src && git init -q -b main && git add -A && git -c user.name=t -c user.email=t@example.com commit -qm test && git config --system --add safe.directory "*"' > "$LOGS/setup.log" 2>&1 \
    || { tail "$LOGS/setup.log"; exit 1; }
docker exec -e USER=ada -e LANG=C.UTF-8 -e KEEP="${KEEP:-0}" -u ada $n nice -n 19 bash -lc /src/tests/arch-in-container.sh | tee "$LOGS/checks.log"; rc=${PIPESTATUS[0]}
grep -q '^PASS' "$LOGS/checks.log" || { echo "no check ran in the container"; rc=1; }      # silence is not a pass
docker cp -q $n:/tmp/nx "$LOGS/" 2>/dev/null; echo "logs: $LOGS, exit $rc"; exit $rc
