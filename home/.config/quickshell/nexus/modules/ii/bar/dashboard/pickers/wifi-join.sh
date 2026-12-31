#!/bin/bash
# Join a Wi-Fi network. $SSID = its name (quoted, never evaluated), $ASK = 1: the password comes on stdin,
# $HIDDEN = 1: the network does not show its name.
# nmcli --ask reads it there, so it is in no command line, environment, file or log.
# Prints one word when it fails: password | gone | other.
export LC_ALL=C.UTF-8
# closing the Dashboard kills this program, but not its child: a try cut off half way leaves a profile with the wrong password
[ -n "${JOINING:-}" ] || { JOINING=1 setsid bash "$0" <&0 & wait $!; exit; }
# a try whose window is gone ends now and tidies up first: later it would delete the profile that this one uses
exec 9<>"${XDG_RUNTIME_DIR:-/tmp}/nexus-wifi-join.lock"
until flock -w 0.5 9; do read -r other < "/proc/self/fd/9"; [ -n "$other" ] && pkill -g "$other" -f 'device wifi connect'; done
echo $$ > "/proc/self/fd/9"
extra=(); [ "$HIDDEN" = 1 ] && extra=(hidden yes)
before=$(nmcli -g UUID connection show </dev/null)
secret=; [ "$ASK" = 1 ] && IFS= read -r secret
# nmcli's prompt already holds the saved password of a known network: Ctrl+U empties it, else the new one is added behind it
try() {
    if [ "$ASK" = 1 ]; then out=$(printf '\025%s\n' "$secret" | INPUTRC=/dev/null nmcli --ask --wait 30 device wifi connect "$SSID" "${extra[@]}" 2>&1); rc=$?
    else out=$(nmcli --wait 30 device wifi connect "$SSID" "${extra[@]}" 2>&1 </dev/null); rc=$?; fi
}
try
# for some seconds after a scan nmcli says at once that a hidden network isn't there, without looking for it
for n in 1 2 3 4 5; do [ "$HIDDEN" = 1 ] && [[ $out == *"No network with SSID"* ]] && { sleep 4; try; }; done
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
