#!/bin/bash
# Emulate a Cloudflare-tunnel-like path for the TEST port only (3390 on loopback):
#   tests/netem.sh on [one-way-delay-ms] [rate-mbit]   (default 20 ms each way = 40 ms RTT, 20 Mbit)
#   tests/netem.sh off
# Other loopback traffic (the live service on 3389, cloudflared) is untouched. Needs root.
set -e
case "${1:-}" in
on)
  D=${2:-20}; R=${3:-20}
  tc qdisc del dev lo root 2>/dev/null || true
  tc qdisc add dev lo root handle 1: prio bands 4 priomap 1 2 2 2 1 2 0 0 1 1 1 1 1 1 1 1
  tc qdisc add dev lo parent 1:4 handle 40: netem delay ${D}ms rate ${R}mbit limit 100000
  tc filter add dev lo parent 1:0 protocol ip prio 1 u32 match ip sport 3390 0xffff flowid 1:4
  tc filter add dev lo parent 1:0 protocol ip prio 1 u32 match ip dport 3390 0xffff flowid 1:4
  ;;
off) tc qdisc del dev lo root 2>/dev/null || true ;;
*) echo "usage: $0 on [delay_ms] [mbit] | off"; exit 1 ;;
esac
tc qdisc show dev lo
