#!/usr/bin/env bash
# NexusOS desktop widgets poller (Server status / Network). Read-only, no sudo.
# Prints one JSON line. Usage:
#   poll.sh server        -> uptime, package temp, disk /, service states, RDP/SSH client counts
#   poll.sh net [check]   -> default-route iface, IPv4, hostname, tunnel state (+ internet check)
# Kept to bash builtins where possible; external forks: df, systemctl x2, ss (server)
# and ip, systemctl, curl only with "check" (net).

LC_ALL=C
mode=$1

case $mode in
server)
    read -r up _ < /proc/uptime
    read -r l1 l5 l15 _ < /proc/loadavg

    # CPU package temperature (m°C): hwmon coretemp "Package id 0", fallback x86_pkg_temp zone
    temp=0
    for h in /sys/class/hwmon/hwmon*; do
        read -r name < "$h/name" 2>/dev/null || continue
        [[ $name == coretemp ]] || continue
        for l in "$h"/temp*_label; do
            read -r lab < "$l" 2>/dev/null
            if [[ $lab == "Package id 0" ]]; then read -r temp < "${l%_label}_input"; break 2; fi
        done
    done
    if [[ $temp == 0 ]]; then
        for z in /sys/class/thermal/thermal_zone*; do
            read -r t < "$z/type" 2>/dev/null
            [[ $t == x86_pkg_temp ]] && { read -r temp < "$z/temp"; break; }
        done
    fi

    { read -r _; read -r dused dsize; } < <(df -B1 --output=used,size / 2>/dev/null)

    states=()
    while read -r s; do states+=("$s"); done < <(systemctl is-active sshd cloudflared 2>/dev/null)
    rdp=$(systemctl --user is-active nexus-rdp 2>/dev/null)

    nrdp=0; nssh=0
    while read -r _ _ local _; do
        case $local in
            *:3389) ((nrdp++)) ;;
            *:22) ((nssh++)) ;;
        esac
    done < <(ss -Htn state established '( sport = :3389 or sport = :22 )' 2>/dev/null)

    printf '{"load1":%s,"load5":%s,"load15":%s,"uptime":%s,"temp":%s,"diskUsed":%s,"diskTotal":%s,"sshd":"%s","cloudflared":"%s","rdp":"%s","rdpClients":%d,"sshClients":%d}\n' \
        "${l1:-0}" "${l5:-0}" "${l15:-0}" "${up%.*}" "${temp:-0}" "${dused:-0}" "${dsize:-0}" "${states[0]:-unknown}" "${states[1]:-unknown}" "${rdp:-unknown}" "$nrdp" "$nssh"
    ;;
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
    cf=$(systemctl is-active cloudflared 2>/dev/null)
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
