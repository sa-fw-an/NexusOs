#!/bin/bash
# Join a Wi-Fi network. $SSID = its name (quoted, never evaluated), $ASK = 1: the password comes on stdin,
# $HIDDEN = 1: the network does not show its name.
# nmcli --ask reads it there, so it is in no command line, environment, file or log.
# Prints one word when it fails: password | gone | other.
export LC_ALL=C.UTF-8
extra=(); [ "$HIDDEN" = 1 ] && extra=(hidden yes)
before=$(nmcli -g UUID connection show </dev/null)
if [ "$ASK" = 1 ]; then out=$(nmcli --ask --wait 30 device wifi connect "$SSID" "${extra[@]}" 2>&1); rc=$?
else out=$(nmcli --wait 30 device wifi connect "$SSID" "${extra[@]}" 2>&1 </dev/null); rc=$?; fi
[ $rc -eq 0 ] && exit 0
# a failed first try leaves a profile with the wrong password: remove it, but only one this try made for this network
nmcli -g UUID connection show </dev/null | while read -r u; do
    grep -qxF -- "$u" <<<"$before" && continue
    [ "$(nmcli -e no -g 802-11-wireless.ssid connection show uuid "$u" </dev/null)" = "$SSID" ] && nmcli connection delete uuid "$u" >/dev/null 2>&1 </dev/null
done
case "$out" in
    *"Secrets were required"*|*"property is invalid"*|*"encryption keys are required"*) echo password ;;
    *"No network with SSID"*) echo gone ;;
    *) echo other ;;
esac
exit $rc
