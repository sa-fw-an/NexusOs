#!/usr/bin/env bash
# NexusOS fingerprint helper for Settings › Fingerprint (fprintd).
#   fp.sh list            -> "device: yes|no|missing" (missing: fprintd is not installed), "stages: N", then one enrolled finger per line ("finger: right-index-finger")
#   fp.sh enroll <finger> -> fprintd-enroll output, line-buffered (Ctrl-C/SIGINT/SIGTERM stops and releases the sensor)
#   fp.sh verify          -> fprintd-verify output, line-buffered
#   fp.sh delete <finger> -> remove one finger
# Must run inside the graphical session (polkit: verify is allowed for the active
# session; enroll/delete ask for authentication through the shell's polkit agent).
set -u
user="$(id -un)"
dev=$(gdbus call --system --dest net.reactivated.Fprint --object-path /net/reactivated/Fprint/Manager \
    --method net.reactivated.Fprint.Manager.GetDefaultDevice 2>/dev/null | grep -o '/net/[A-Za-z0-9/]*')
dev=${dev:-/net/reactivated/Fprint/Device/0}

case "${1:-}" in
    list)
        command -v fprintd-list >/dev/null || { echo "device: missing"; exit 0; }
        out="$(fprintd-list "$user" 2>&1)"
        if grep -q "No devices available" <<<"$out" || ! grep -q "Device at" <<<"$out"; then
            echo "device: no"
            printf '%s\n' "$out" | sed 's/^/error: /' | tail -n 3
            exit 0
        fi
        echo "device: yes"
        n="$(gdbus call --system --dest net.reactivated.Fprint --object-path "$dev" \
            --method org.freedesktop.DBus.Properties.Get net.reactivated.Fprint.Device num-enroll-stages 2>/dev/null \
            | grep -o '[0-9]\+' | head -1)"
        echo "stages: ${n:-15}"
        if grep -q "PermissionDenied\|Not Authorized" <<<"$out"; then echo "error: permission"; exit 0; fi
        printf '%s\n' "$out" | sed -n 's/^ *- #[0-9]*: *\([a-z-]*\).*/finger: \1/p'
        ;;
    enroll)
        [ -n "${2:-}" ] || { echo "usage: fp.sh enroll <finger>" >&2; exit 2; }
        exec stdbuf -oL -eL fprintd-enroll -f "$2" 2>&1
        ;;
    verify)
        exec stdbuf -oL -eL fprintd-verify -f any 2>&1
        ;;
    delete)
        [ -n "${2:-}" ] || { echo "usage: fp.sh delete <finger>" >&2; exit 2; }
        exec fprintd-delete "$user" -f "$2" 2>&1
        ;;
    *)
        sed -n '2,8p' "$0"; exit 2 ;;
esac
