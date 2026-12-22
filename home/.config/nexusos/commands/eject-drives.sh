#!/bin/bash
# @title Eject drives
# @icon eject
# @mode silent
# unmounts and powers off every mounted USB stick / SD card (removable or hot-plug drives under
# /run/media), like the eject button in Nautilus' sidebar. Internal disks are never touched.
# Listing adapted from Omarchy bin/omarchy-drive-unmount (MIT).
n=0; fail=""
while read -r dev mp; do
    [ -n "$mp" ] || continue
    case "$mp" in /run/media/*|/media/*) ;; *) continue ;; esac
    if udisksctl unmount --no-user-interaction -b "$dev" >/dev/null 2>&1; then
        n=$((n + 1))
        parent=$(lsblk -no PKNAME "$dev" | head -n 1)
        [ -n "$parent" ] && udisksctl power-off --no-user-interaction -b "/dev/$parent" >/dev/null 2>&1
    else
        fail="$fail ${mp##*/}"
    fi
done < <(lsblk -rpno PATH,MOUNTPOINT,RM,HOTPLUG | awk '($3 == 1 || $4 == 1) && $2 != "" { print $1, $2 }')
[ -n "$fail" ] && echo "In use, close the files on it first:$fail" && exit 1
[ "$n" = 0 ] && echo "No drives to eject" || echo "Ejected $n drive(s). It is safe to unplug them."
