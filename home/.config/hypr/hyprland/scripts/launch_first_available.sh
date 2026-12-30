#!/usr/bin/env bash
names=""
for cmd in "$@"; do
    [[ -z "$cmd" ]] && continue
    read -ra word <<<"${cmd#command -v * && }"
    app=${word[0]}
    there=1; eval "command -v $app" >/dev/null 2>&1 || there=0
    # what runs inside the terminal must be there too ("kitty -1 fish -c btop"), else the terminal closes at once
    [[ $app != kitty ]] || for p in "${word[@]:1}"; do
        [[ $p == -* ]] || { app=$p; command -v "$p" >/dev/null 2>&1 || there=0; }
    done
    names+="$app, "
    [[ $there = 1 ]] || continue
    eval "$cmd" &
    exit
done
# none of the apps is installed: name them, so the shortcut does not fail silently
notify-send -a System -i dialog-information -t 4000 -h int:transient:1 "Nothing to open" "None of these apps is installed: ${names%, }"
exit 1
