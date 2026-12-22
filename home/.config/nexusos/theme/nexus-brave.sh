#!/usr/bin/env bash
# Brave: theme colour = window surface (background), scheme follows light/dark ("device") via a managed policy
# (pattern: omarchy-theme-set-browser). Root half: /usr/local/bin/nexus-brave-policy (sudoers zz-nexus-brave-policy).
bg=$(jq -r '.background // empty' "$HOME/.local/state/quickshell/user/generated/colors.json" 2>/dev/null | tr -d '#' | tr 'A-F' 'a-f')
if [[ $bg =~ ^[0-9a-f]{6}$ && -x /usr/local/bin/nexus-brave-policy ]] && command -v brave >/dev/null; then
    want='{"BrowserThemeColor": "#'"$bg"'", "BrowserColorScheme": "device"}'
    if [[ "$(cat /etc/brave/policies/managed/nexus-theme.json 2>/dev/null)" != "$want" ]]; then
        sudo -n /usr/local/bin/nexus-brave-policy "$bg" && pgrep -x brave >/dev/null \
            && { brave --refresh-platform-policy --no-startup-window >/dev/null 2>&1 & }
    fi
fi
