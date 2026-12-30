#!/usr/bin/env bash
# services.sh UNIT...: the state of services of the user, one line each: unit <tab> state <tab> description
for unit; do
    [[ -n $unit ]] || continue
    systemctl --user show -p ActiveState -p LoadState -p Description -- "$unit" 2>/dev/null | {
        state=unknown load='' about=$unit # what is said when systemd does not answer
        while IFS='=' read -r key value; do case $key in ActiveState) state=$value ;; LoadState) load=$value ;; Description) about=$value ;; esac; done
        [[ $load == not-found ]] && state=missing
        printf '%s\t%s\t%s\n' "$unit" "$state" "$about"
    }
done
