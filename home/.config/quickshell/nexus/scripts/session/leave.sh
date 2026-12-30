#!/usr/bin/env bash
# leave.sh logout|restart|shutdown|firmware [now]
# Asks every window to close and then ends the session, restarts or shuts down. A program that asks to save its work
# stays open; it is named on stdout and everything waits for it, as macOS, GNOME and KDE do. "now" leaves it out.
# Stopping this script (Cancel) stops everything: nothing has been decided before the last lines.
#   stdout: wait<TAB>address<TAB>class<TAB>title   one line per window that is still open, then "."
#           unknown                                the list of windows cannot be read
#           busy                                   programs are being installed or updated
#           refused                                the system does not allow it; every window is still open, and it was said
#           go
set -u
what=${1:-} now=${2:-}
case $what in logout) can=;; restart) can=CanReboot;; firmware) can="CanReboot CanRebootToFirmwareSetup";; shutdown) can=CanPowerOff;; *) echo "leave.sh: logout, restart, shutdown or firmware" >&2; exit 64;; esac
lua() { timeout 2 hyprctl eval "$1" >/dev/null 2>&1; }
updating() { local s p; read -r s p _ 2>/dev/null < "$HOME/.cache/nexus/update.state" && [ "$s" = running ] && [ "$(cat "/proc/$p/comm" 2>/dev/null)" = nexus-update ]; } # it also builds, after the packages
set -o pipefail
# without the question of leave-key.sh; fails when there is no answer, an empty or a broken one: that is not the same as "no windows"
windows() { timeout 2 hyprctl clients -j 2>/dev/null | jq -e 'arrays' 2>/dev/null | jq -r '.[] | select(.mapped != false and .class != "hyprland-dialog") | [.address, (if (.class // "") == "" then .initialClass else .class end), ((.title // "") | gsub("[\\t\\n\u001f]"; " ")), .pid] | map(. // "" | tostring) | join("\u001f")'; }

# a refusal is said here, for every way that leads here. NEXUS_NO_SHELL (leave-key.sh): nobody shows notifications then, Hyprland draws it
say() {
    if [ -n "${NEXUS_NO_SHELL:-}" ]; then timeout 2 hyprctl notify 3 12000 0 "fontsize:18 $1. $2" >/dev/null 2>&1
    else timeout 5 notify-send -a NexusOS -u critical -i dialog-error "$1" "$2"; fi
}
for ask in $can; do # asked first: a refusal must not cost anybody the open windows
    answer=$(busctl call org.freedesktop.login1 /org/freedesktop/login1 org.freedesktop.login1.Manager "$ask" 2>/dev/null)
    case $ask$answer in
        CanRebootToFirmwareSetup*'"na"'*) echo refused; say "This computer can't restart into its firmware" "Restart it and press its setup key at the start, often F2 or Del. Your windows are still open."; exit 1;;
        *'"no"'*|*'"na"'*) echo refused; say "The system does not allow this now" "Another person or program is using this computer. Your windows are still open."; exit 1;;
    esac
done

# "Reopen windows after a restart" keeps the list from before; with "now" it was kept already
[ "$now" = now ] && lua 'if NXSESSION then NXSESSION.paused = true end' || lua 'if NXSESSION then NXSESSION.save(); NXSESSION.paused = true end'
done=
stop() { [ -n "$done" ] || lua 'if NXSESSION then NXSESSION.resume() end'; }
trap stop EXIT; trap 'exit 130' INT TERM HUP

if [ "$now" != now ]; then
    # Browsers keep all their windows for the next start only when they are told to quit, not when the windows are
    # closed one after the other: they are told last, by SIGTERM, when nobody else is waiting.
    browser='^(brave.*|chromium.*|google-chrome.*|microsoft-edge.*|vivaldi.*|opera.*|firefox.*|org\.mozilla\.firefox|librewolf.*|zen.*)$'
    last='' n=0 quit=0 asked=0 deaf=0
    while :; do
        shown='' left='' told=''
        if list=$(windows); then
            deaf=0
            while IFS=$'\x1f' read -r address class title pid; do
                [ -n "$address" ] || continue
                if [ $quit = 0 ] && [[ ${class,,} =~ $browser ]]; then told+="$address $pid"$'\n'; continue; fi
                left+="wait"$'\t'"$address"$'\t'"$class"$'\t'"$title"$'\n'
                # each window is asked once; one that opened meanwhile (a question of the program) is left alone
                [ $asked = 1 ] || timeout 2 hyprctl dispatch "hl.dsp.window.close({ window = \"address:$address\" })" >/dev/null
            done <<<"$list"
            asked=1
        else # no answer is not "nothing is open": stay, and say so
            deaf=$((deaf + 1))
            if [ $deaf -ge 8 ]; then shown=$'unknown\n'; else sleep 0.25; continue; fi
        fi
        { "$HOME/.local/bin/nexus-pkg" is-busy >/dev/null 2>&1 || updating; } && shown+=$'busy\n'
        if [ -z "$left$shown" ]; then
            [ -n "$told" ] || break
            while read -r address pid; do [ -n "$pid" ] && [ "$pid" -gt 1 ] && kill -TERM "$pid" 2>/dev/null; done < <(sort -u -k2 <<<"$told")
            quit=1 n=-14 # five seconds to save their windows, then they are named like everybody else
        elif [ $n -ge 6 ] || [ $deaf -gt 0 ]; then # 1.5 s are enough for a program that has nothing to ask
            shown=$left$shown
            if [ "$shown" != "$last" ]; then
                printf '%s.\n' "$shown"
                # the question of the program must be visible; the pointer stays where it is, otherwise it lands in the
                # middle of that question, on "Discard", and a click meant for Cancel throws the work away
                [ -n "$left" ] && [ -z "$last" ] && lua "require('custom.still')(function() hl.dispatch(hl.dsp.focus({ window = 'address:$(cut -f2 <<<"$left" | head -1)' })) end)"
                last=$shown
            fi
        fi
        n=$((n + 1))
        sleep 0.25
    done
fi

# A change of the password (Settings) gives the login and the store of app passwords the new one: it is not cut in two.
for _ in {1..100}; do pgrep -u "$UID" -f '^/usr/bin/python3 -I .*/nexus-passwd$' >/dev/null || break; sleep 0.25; done
# What the desktop and the search still hold in memory goes to the disk now; a frozen one costs two seconds, no more.
# Before "go": Cancel still counts here.
for shell in nexus spotlight; do timeout -k 1 2 qs -c $shell ipc --any-display call store save </dev/null >/dev/null 2>&1 & done
wait
# "Reopen windows": the end of this session was wanted, so the next start need not suspect that reopening them broke it
rm -f "$HOME/.local/state/nexus/session/restored"
echo go
done=1
fail() { done=; say "$1 didn't go through" "The system refused it (another user, a program blocking it, or no permission)."; exit 1; }
case $what in
    logout)   pkill -i Hyprland || fail "Log out" ;;
    restart)  systemctl reboot || loginctl reboot || fail "Restart" ;;
    shutdown) systemctl poweroff || loginctl poweroff || fail "Shut down" ;;
    firmware) systemctl reboot --firmware-setup || loginctl reboot --firmware-setup || fail "Restart to firmware" ;;
esac
