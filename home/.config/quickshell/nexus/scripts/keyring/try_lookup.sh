#!/usr/bin/env bash
# Prints the stored entry. Exit: 0 = here it is, 1 = there is certainly none, 2 = locked, 3 = could not be read.
# Only 1 allows KeyringStorage.qml to begin a new entry, so a lookup that merely failed must never end in 1.

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

data=$(secret-tool lookup 'application' 'nexusos')
code=$?
if [[ -n "$data" ]]; then
    [[ $code -eq 0 ]] || exit 3
    printf '%s\n' "$data"
    exit 0
fi
secrets() { busctl --user call org.freedesktop.secrets /org/freedesktop/secrets org.freedesktop.Secret.Service "$@" 2>/dev/null; }
if ! "${SCRIPT_DIR}/is_unlocked.sh"; then
    # A keyring without a password (automatic sign-in) says "locked" until somebody asks for it. This opens such a one only:
    # for any other the service offers a password window, which is not opened here.
    default=$(secrets ReadAlias s default)
    if [[ "$default" == 'o "/"' ]]; then # no keyring at all yet: the first entry makes one
        busctl --user get-property org.freedesktop.secrets /org/freedesktop/secrets/collection/login org.freedesktop.Secret.Collection Locked >/dev/null 2>&1 && exit 2
    else
        secrets Unlock ao 1 "$(cut -d'"' -f2 <<< "$default")" >/dev/null
        "${SCRIPT_DIR}/is_unlocked.sh" || exit 2
    fi
fi
[[ $code -eq 1 ]] || exit 3
# secret-tool ends in 1 for "not there" and for every error alike: ask the service itself which entries match
found=$(busctl --user call org.freedesktop.secrets /org/freedesktop/secrets \
    org.freedesktop.Secret.Service SearchItems 'a{ss}' 1 application nexusos) || exit 3
[[ "$found" == "aoao 0 0" ]] || exit 3
exit 1
