#!/usr/bin/env bash
# Based on https://unix.stackexchange.com/a/602935

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Skip if already unlocked
if "${SCRIPT_DIR}/is_unlocked.sh"; then
    exit 1
fi

# Prompt for password if not provided
password=$UNLOCK_PASSWORD
unset UNLOCK_PASSWORD # the daemon below lives as long as the session and would keep it in its environment
if [[ -z "$password" ]]; then
    echo -n 'Login password: ' >&2
    IFS= read -rs password || exit 1
fi

# Unlock
killall -q -u "$(whoami)" gnome-keyring-daemon
eval "$(printf %s "$password" \
           | gnome-keyring-daemon --daemonize --login \
           | sed -e 's/^/export /')"
unset password
echo '' >&2
