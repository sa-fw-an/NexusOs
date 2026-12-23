#!/bin/bash
# Turn on a Wi-Fi hotspot named $SSID. Its password comes on stdin and goes to nmcli's passwd-file, also on stdin, so
# it is in no command line, environment, file of ours or log. Same settings as `nmcli device wifi hotspot`.
export LC_ALL=C.UTF-8
u=6e657875-736f-4873-8074-73706f740001 # always the same profile, so starting again replaces ours and no other
nmcli connection delete uuid $u >/dev/null 2>&1 </dev/null
nmcli connection add type wifi ifname '*' con-name "$SSID" ssid "$SSID" connection.uuid $u connection.autoconnect no \
    802-11-wireless.mode ap 802-11-wireless-security.key-mgmt wpa-psk 802-11-wireless-security.proto rsn \
    802-11-wireless-security.pairwise ccmp 802-11-wireless-security.group ccmp ipv4.method shared ipv6.method ignore >/dev/null 2>&1 </dev/null || exit 1
{ printf '802-11-wireless-security.psk:'; cat; } | nmcli --wait 30 connection up uuid $u passwd-file /dev/stdin >/dev/null 2>&1
rc=${PIPESTATUS[1]}
[ $rc -eq 0 ] || nmcli connection delete uuid $u >/dev/null 2>&1 </dev/null
exit $rc
