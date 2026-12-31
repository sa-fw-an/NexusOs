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
    fam4=1
    # a network with IPv6 only: its default route stands in a list of its own, where lo has one that leads nowhere
    [[ -n $iface ]] || while read -r dest bits _ _ _ _ _ _ _ i; do
        [[ $dest == 00000000000000000000000000000000 && $bits == 00 && $i != lo ]] && { iface=$i fam4=0; break; }
    done 2>/dev/null < /proc/net/ipv6_route
    ip=""
    if [[ -n $iface ]]; then
        while read -r _ _ fam addr _; do
            [[ $fam == inet* ]] && { ip=${addr%/*}; break; }
        done < <(if ((fam4)); then ip -4 -o addr show dev "$iface"; else ip -6 -o addr show dev "$iface" scope global; fi 2>/dev/null)
    fi
    read -r _ cf _ < <("${0%/*}/../server/units.sh")
    http=-1
    if [[ $2 == check ]]; then
        if [[ -n $iface ]]; then
            http=$(curl -s -m 3 -o /dev/null -w '%{http_code}' "$( ((fam4)) && echo https://1.1.1.1 || echo 'https://[2606:4700:4700::1111]')" 2>/dev/null)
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
