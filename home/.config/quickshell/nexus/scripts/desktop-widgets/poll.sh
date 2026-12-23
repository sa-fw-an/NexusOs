#!/usr/bin/env bash
# NexusOS desktop Network widget poller. Read-only, no sudo.
# Prints one JSON line. Usage:
#   poll.sh net [check]   -> default-route iface, IPv4, hostname, tunnel state (+ internet check)
# Bash builtins where possible; external: ip, systemctl, and curl only with "check".

LC_ALL=C
mode=$1

case $mode in
net)
    read -r host < /proc/sys/kernel/hostname
    iface=""
    { read -r _; while read -r i dest _; do [[ $dest == 00000000 ]] && { iface=$i; break; }; done; } < /proc/net/route
    ip=""
    if [[ -n $iface ]]; then
        while read -r _ _ fam addr _; do
            [[ $fam == inet ]] && { ip=${addr%/*}; break; }
        done < <(ip -4 -o addr show dev "$iface" 2>/dev/null)
    fi
    read -r _ cf _ < <("${0%/*}/../server/units.sh")
    http=-1
    if [[ $2 == check ]]; then
        if [[ -n $iface ]]; then
            http=$(curl -s -m 3 -o /dev/null -w '%{http_code}' https://1.1.1.1 2>/dev/null)
            http=$((10#${http:-0}))
        else
            http=0
        fi
    fi
    printf '{"host":"%s","iface":"%s","ip":"%s","cloudflared":"%s","http":%d}\n' "$host" "$iface" "$ip" "${cf:-unknown}" "$http"
    ;;
*)
    echo '{}'
    ;;
esac
