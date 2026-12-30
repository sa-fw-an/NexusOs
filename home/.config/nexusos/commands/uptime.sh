#!/bin/sh
# @title Uptime
# @icon schedule
# @mode output
uptime -p | sed 's/^up /Up /'
echo "Since $(uptime -s)"
awk '{ printf "Load %s %s %s\n", $1, $2, $3 }' /proc/loadavg
LC_ALL=C free -h | awk '/^Mem:/ { print "Memory " $3 " used of " $2 }'
