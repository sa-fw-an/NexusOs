#!/usr/bin/env bash
for cmd in "$@"; do
    [[ -z "$cmd" ]] && continue
    eval "command -v ${cmd%% *}" >/dev/null 2>&1 || continue
    eval "$cmd" &
    exit
done
# none of the apps is installed: name them, so the shortcut does not fail silently
names=$(for c in "$@"; do c=${c#command -v }; c=${c%% *}; printf '%s, ' "$c"; done)
notify-send -a System -i dialog-information -t 4000 -h int:transient:1 "Nothing to open" "None of these apps is installed: ${names%, }"
exit 1
