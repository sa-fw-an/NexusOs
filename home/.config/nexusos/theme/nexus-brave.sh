#!/usr/bin/env bash
# Brave: theme colour = window surface (background), scheme follows light/dark ("device") via a managed policy
# (pattern: omarchy-theme-set-browser). Root half: /usr/local/bin/nexus-brave-policy (sudoers zz-nexus-brave-policy).
bg=$(jq -r '.background // empty' "$HOME/.local/state/quickshell/user/generated/colors.json" 2>/dev/null | tr -d '#' | tr 'A-F' 'a-f')
if [[ $bg =~ ^[0-9a-f]{6}$ && -x /usr/local/bin/nexus-brave-policy ]] && command -v brave >/dev/null; then
    want='{"BrowserThemeColor": "#'"$bg"'", "BrowserColorScheme": "device"}'
    if [[ "$(cat /etc/brave/policies/managed/nexus-theme.json 2>/dev/null)" != "$want" ]]; then
        # Only a Brave that runs with the normal profile is told: with none, or one with another profile, this call would
        # start a hidden Brave that stays. And it gets none of the caller's locks (8, 9: switchwall.sh), or the next
        # light/dark change would wait for it.
        pid=$(readlink "${XDG_CONFIG_HOME:-$HOME/.config}/BraveSoftware/Brave-Browser/SingletonLock"); pid=${pid##*-}
        sudo -n /usr/local/bin/nexus-brave-policy "$bg" && [[ $pid =~ ^[0-9]+$ && "$(cat "/proc/$pid/comm" 2>/dev/null)" == brave ]] \
            && { brave --refresh-platform-policy --no-startup-window >/dev/null 2>&1 8>&- 9>&- & }
    fi
fi
