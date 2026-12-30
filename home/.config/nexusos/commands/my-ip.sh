#!/bin/sh
# @title My IP
# @icon lan
# @mode output
# Local addresses of every interface that is up, then the public address (3 s timeout).
ip -4 -brief address show up | awk '$1 != "lo" {
    for (i = 3; i <= NF; i++) {    # an interface can have several; "peer" and "metric" stand before a value of their own
        if ($i == "peer" || $i == "metric") { i++; continue }
        a = $i; sub(/\/.*/, "", a); printf "%-14s %s\n", $1, a
    }
}'
pub=$(curl -fsS --max-time 3 https://api.ipify.org 2>/dev/null)
echo "public         ${pub:-unavailable (offline?)}"
