#!/usr/bin/env bash
# The login keyring, or the default one where there is no login keyring: with automatic sign-in nothing makes one.
locked_state=$(for name in collection/login aliases/default; do
    busctl --user get-property org.freedesktop.secrets "/org/freedesktop/secrets/$name" \
        org.freedesktop.Secret.Collection Locked 2>/dev/null && break
done)
if [[ "${locked_state}" == "b false" ]]; then
    echo 'Keyring is unlocked' >&2
    exit 0
else
    echo 'Keyring is locked' >&2
    exit 1
fi
