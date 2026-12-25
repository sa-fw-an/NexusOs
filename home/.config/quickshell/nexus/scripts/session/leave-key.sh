#!/usr/bin/env bash
# leave-key.sh logout|restart|shutdown   for a key: the shell asks and waits (services/session). When the shell does not
# answer, this asks in its place, with a window that does not need it: nothing unsaved is lost because of a frozen shell.
# When even that is not possible it stays on; holding the power key is the way out of a dead desktop.
set -u
what=${1:-}
case $what in logout) verb="Log out";; restart) verb=Restart;; shutdown) verb="Shut down";; *) echo "leave-key.sh: logout, restart or shutdown" >&2; exit 64;; esac
# with the time: a shell that wakes up later must not start leaving then
timeout 3 qs -c nexus ipc call session leaveAt "$what" "$(date +%s)" >/dev/null 2>&1 && exit 0

exec {lock}>"${XDG_RUNTIME_DIR:-/tmp}/nexus-leave.lock"; flock -n "$lock" || exit 0
# at once: the window below can take long on a computer that is in trouble, and then the power button is pressed. Hyprland draws this itself.
timeout 2 hyprctl notify 1 12000 0 "fontsize:18 $verb: the desktop does not answer. Open programs are asked to close, one moment." >/dev/null 2>&1 &
leave=$(dirname "$(realpath "$0")")/leave.sh
answer=$(mktemp) || exit 1
export NEXUS_NO_SHELL=1 # leave.sh: a refusal is drawn by Hyprland
dialog='' shown=0 asked=0 last=() seen='' blind='' told=0
hide() { [ -z "$dialog" ] || { kill "$dialog" 2>/dev/null; wait "$dialog" 2>/dev/null; dialog=''; }; : > "$answer"; }
ask() { # title, text
    hide; shown=$SECONDS asked=${EPOCHREALTIME//[.,]/} seen='' blind=''; last=("$@")
    hyprland-dialog --title "$verb" --apptitle "$1" --text "$2" --buttons "Cancel;$verb without saving" > "$answer" 2>/dev/null {lock}>&- & dialog=$!
}
# The program of that window can run and draw nothing (no usable graphics): then the compositor says it, again and again as
# long as it is waited for, and after 2 minutes the computer simply stays on: nobody could press Cancel.
look() {
    [ -n "$blind" ] || { [ -n "$dialog" ] && [ -z "$seen" ] && [ $((SECONDS - shown)) -ge 4 ]; } || return
    # by its process: Hyprland's own "not responding" window has the same class
    if [ -z "$blind" ] && timeout 2 hyprctl clients 2>/dev/null | grep -qx "[[:space:]]*pid: $dialog"; then seen=1; return; fi
    if [ $((SECONDS - shown)) -ge 120 ]; then
        timeout 2 hyprctl notify 1 10000 0 "fontsize:18 $verb was cancelled: a program is still open." >/dev/null 2>&1; exit 0
    fi
    [ $told != 0 ] && [ $((SECONDS - told)) -lt 14 ] && return
    told=$SECONDS; timeout 2 hyprctl notify 0 15000 0 "fontsize:18 $verb goes on by itself when everything is closed. ${last[0]//$'\n'/ }" >/dev/null 2>&1
}
coproc LEAVE { exec {lock}>&-; exec "$leave" "$what"; }
pid=$LEAVE_PID; exec {out}<&"${LEAVE[0]}"
trap 'hide; kill "$pid" 2>/dev/null; rm -f "$answer"' EXIT
names='' title='' text=''
while :; do
    if IFS=$'\t' read -r -t 0.5 -u "$out" word _ class window; then
        case $word in
            wait) names+="${names:+, }${window:-$class}" ;;
            unknown) title="Is everything saved?" text="The desktop does not say which programs are open. Look at them yourself before you go on." ;;
            busy) title="Programs are being installed" text="Stopping now can break the system. It goes on by itself when they are finished." ;;
            .)  [ -n "$title" ] || { title="Still open: ${names:0:200}"; text="Save your work there. It goes on by itself as soon as everything is closed."; }
                ask "$title" "$text"; names='' title='' text='' ;;
            go|refused) hide; wait "$pid"; exit ;;
        esac
    elif [ $? -le 128 ]; then exit 1 # the other end is gone
    fi
    if [ -n "$dialog" ] && ! kill -0 "$dialog" 2>/dev/null; then
        wait "$dialog"; code=$?; said=$(<"$answer"); dialog=''
        # an answer in the first second was meant for something else (the window itself needs part of it): ask again
        if [[ $said == *without* ]] && [ $((${EPOCHREALTIME//[.,]/} - asked)) -lt 1000000 ]; then ask "${last[@]}"
        elif [[ $said == *without* ]]; then kill "$pid" 2>/dev/null; wait "$pid"; rm -f "$answer"; trap - EXIT; exec "$leave" "$what" now {lock}>&-
        elif [ -z "$said" ] && [ $code != 0 ] && [ $((SECONDS - shown)) -le 1 ]; then blind=1 # no such window here
        else exit 0; fi # Cancel, or the window was closed
    fi
    look
done
