#!/bin/sh
# @title My IP
# @icon lan
# @mode output
# Local addresses of every interface that is up, then the public address (3 s timeout).
ip -4 -brief address show up | awk '$1 != "lo" { sub(/\/.*/, "", $3); printf "%-14s %s\n", $1, $3 }'
pub=$(curl -fsS --max-time 3 https://api.ipify.org 2>/dev/null)
echo "public         ${pub:-unavailable (offline?)}"
