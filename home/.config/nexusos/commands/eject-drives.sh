#!/bin/bash
# @title Eject drives
# @icon eject
# @mode silent
# unmounts and powers off every mounted USB stick / SD card (removable or hot-plug drives under
# /run/media), like the eject button in Nautilus' sidebar. Internal disks are never touched.
# Listing adapted from Omarchy bin/omarchy-drive-unmount (MIT).
n=0; fail=""
for disk in $(lsblk -dnrpo PATH,RM,HOTPLUG | awk '$2 == 1 || $3 == 1 { print $1 }'); do
    out=0 busy=0
    # by drive: the opened part of an encrypted one does not count as removable itself
    while read -r dev mp; do
        case "$mp" in /run/media/*|/media/*) ;; *) continue ;; esac
        if udisksctl unmount --no-user-interaction -b "$dev" >/dev/null 2>&1; then out=1
        else busy=1; printf -v name '%b' "${mp##*/}"; fail="$fail $name"; fi # lsblk writes a space as \x20
    done < <(lsblk -nrpo PATH,MOUNTPOINT "$disk")
    [ $out = 1 ] && [ $busy = 0 ] || continue
    # an encrypted one is locked again; an unlocked one can't be switched off
    for dev in $(lsblk -nrpo TYPE,PKNAME "$disk" | awk '$1 == "crypt" { print $2 }'); do
        udisksctl lock --no-user-interaction -b "$dev" >/dev/null 2>&1 || { busy=1; fail="$fail ${dev##*/}"; }
    done
    [ $busy = 0 ] || continue
    n=$((n + 1))
    udisksctl power-off --no-user-interaction -b "$disk" >/dev/null 2>&1 # a card reader has no such thing
done
[ -n "$fail" ] && echo "In use, close the files on it first:$fail" && exit 1
[ "$n" = 0 ] && echo "No drives to eject" || echo "Ejected $n drive(s). It is safe to unplug them."
