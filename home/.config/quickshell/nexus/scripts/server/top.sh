#!/usr/bin/env bash
# top.sh [COUNT]: the programs that use the most memory and processor now, all processes of one name together.
# One line each: name <tab> memory in KiB <tab> percent of the whole processor. Two looks, one second apart.
export LC_ALL=C
# HOME and XDG_CONFIG_HOME: a toprc of the user can leave out or rename the columns
HOME=/nonexistent XDG_CONFIG_HOME=/nonexistent top -b -n 2 -d 1 -w 512 -E k -e k -o %MEM 2>/dev/null | awk -v n="${1:-7}" -v cores="$(nproc)" '
    function kib(v) { return v * (v ~ /m$/ ? 1024 : v ~ /g$/ ? 1048576 : v ~ /t$/ ? 1073741824 : 1) } # too wide for its column: 12.3g
    /^ *PID / { look++; for (i = 1; i <= NF; i++) at[$i] = i; next }
    /^top - / { inside = 0 }
    look == 2 && NF >= at["COMMAND"] {
        name = $at["COMMAND"]; for (i = at["COMMAND"] + 1; i <= NF; i++) name = name " " $i
        sub(/-?MainThread$/, "", name); if (name == "") name = "node" # what node calls its processes
        if (name == "top" || name == "awk" || name ~ /^kworker/) next
        mem[name] += kib($at["RES"]); cpu[name] += $at["%CPU"] / cores
    }
    END { for (p in mem) printf "%s\t%d\t%.1f\n", p, mem[p], cpu[p] }' | sort -t $'\t' -k2,2nr | head -n "${1:-7}"
