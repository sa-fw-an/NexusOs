#!/usr/bin/env bash
# units.sh: the state of the SSH server, the Cloudflare tunnel and Remote Desktop, as three words on one line.
# "off" = not installed, or switched off on purpose; anything but "active" and "off" needs a look.
one() { # one <system|user> <unit>...: the first unit that is running or meant to run
    local scope=$1; shift
    systemctl "--$scope" show -p Id,ActiveState,UnitFileState "$@" 2>/dev/null | {
        word=off
        while IFS='=' read -r key value; do
            case $key in
                ActiveState) state=$value ;;
                UnitFileState)
                    if [[ $state == active ]]; then word=active
                    elif [[ $word == off && $state != inactive || $word == off && $value == enabled* ]]; then word=$state; fi ;;
            esac
        done
        echo "$word"
    }
}
# Debian and Ubuntu call the server ssh, and may start it from a socket
echo "$(one system sshd.service ssh.service sshd.socket ssh.socket) $(one system cloudflared.service) $(one user nexus-rdp.service)"
