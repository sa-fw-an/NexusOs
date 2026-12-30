#!/usr/bin/env bash
# top.sh [COUNT]: the programs that use the most memory and processor now, all processes of one name together.
# One line each: name <tab> memory in KiB <tab> percent of the whole processor. Two looks, one second apart.
# Memory that several processes share counts once (Pss); for processes of others only the plain size can be read.
export LC_ALL=C
n=${1:-7}
declare -A mem=() cpu=()
while IFS=$'\t' read -r name _ share pids; do
    sum=0
    for one in $pids; do
        size=${one#*:} pss=''
        while read -r key value _; do [[ $key == Pss: ]] && { pss=$value; break; }; done 2>/dev/null < "/proc/${one%%:*}/smaps_rollup"
        sum=$((sum + ${pss:-$size}))
    done
    mem[$name]=$sum cpu[$name]=$share
# HOME and XDG_CONFIG_HOME: a toprc of the user can leave out or rename the columns
done < <(HOME=/nonexistent XDG_CONFIG_HOME=/nonexistent top -b -n 2 -d 1 -w 512 -E k -e k -o %MEM 2>/dev/null | awk -v cores="$(nproc)" '
    function kib(v) { return v * (v ~ /m$/ ? 1024 : v ~ /g$/ ? 1048576 : v ~ /t$/ ? 1073741824 : 1) }
    /^ *PID / { look++; for (i = 1; i <= NF; i++) at[$i] = i; next }
    look == 2 && at["COMMAND"] && NF >= at["COMMAND"] {
        name = $at["COMMAND"]; for (i = at["COMMAND"] + 1; i <= NF; i++) name = name " " $i
        sub(/-?MainThread$/, "", name); if (name == "") name = "node" # what node calls its processes
        if (name == "top" || name == "awk" || name ~ /^kworker/) next
        k = kib($at["RES"]); mem[name] += k; cpu[name] += $at["%CPU"] / cores; pids[name] = pids[name] " " $1 ":" sprintf("%d", k)
    }
    END { for (p in mem) printf "%s\t%d\t%.1f\t%s\n", p, mem[p], cpu[p], pids[p] }' | sort -t $'\t' -k2,2nr | head -n $((n + 6)))
for name in "${!mem[@]}"; do printf '%s\t%d\t%s\n' "$name" "${mem[$name]}" "${cpu[$name]}"; done | sort -t $'\t' -k2,2nr | head -n "$n"
