#!/bin/bash
# guard.sh [NEXUS-LOCK]: the guard (nexus-lock) against a pretend Hyprland and a pretend shell. Touches no session.
# qs is a copy of bash: `qs -c nexus ...` runs the function `nexus` below, and /proc shows it as the real one.
set -u
# The guard looks through /proc for the shell and ends it when it hangs: with its own processes only, it can never reach the real one
if [ "${1:-}" != --inside ]; then
    unshare --user --map-current-user --pid --fork --kill-child --mount-proc true 2>/dev/null || { echo "guard: left out, this system has no process namespaces for users"; exit 2; }
    exec unshare --user --map-current-user --pid --fork --kill-child --mount-proc bash "$(realpath "$0")" --inside "$@"
fi
shift; ! pidof -q Hyprland || { echo "guard: a real Hyprland can be seen from here, stopped"; exit 2; }
G=$(realpath "${1:-$HOME/.local/bin/nexus-lock}"); T=$(mktemp -d); good=0; all=0
trap 'kill $(cat "$T"/pids 2>/dev/null) 2>/dev/null; rm -rf "$T"' EXIT
export HOME=$T XDG_RUNTIME_DIR=$T/run PATH=$T/bin:$PATH BASH_ENV=$T/env T
echo On > "$T/dpms"; export NEXUS_LOCK_DPMS=$T/dpms NEXUS_LOCK_PSI=$T/psi NEXUS_LOCK_GIVEUP=55000
mkdir -p "$T"/{psi,bin,run/hypr/x,.local/bin,.cache/nexus}
cp "$(command -v bash)" "$T/bin/qs"; cp "$(command -v bash)" "$T/bin/hyprlock"; cp "$(command -v bash)" "$T/bin/Hyprland"
cat > "$T/env" <<'X'
[ "${0##*/}" = nexus-lock ] || {
A=("$@"); up() { echo $BASHPID >> $T/pids; while :; do read -r -t 0.2 <> <(:); done; }
nexus() { if [ "$0" = ipc ]; then [ -e $T/mute ] && { sleep 6; return; }; case ${A[2]:-} in state) cat $T/shell-says ;; covered) [ -e $T/bare ] && echo false || echo true ;; *) echo "${A[2]}" >> $T/calls ;; esac; else up; fi; }
lock-standin() { if [ "$0" = ipc ]; then case ${A[2]:-} in state) echo secure ;; esac; else echo standin >> $T/calls; [ -e $T/no-standin ] && exit 1; [ -e $T/slow-standin ] && sleep 30; echo asked > $T/run/nexus-lock.standin; echo '{"locked": true}' > $T/locked; up; fi; }
list() { :; }; export -f up nexus lock-standin; }
X
cat > "$T/bin/hyprctl" <<'X'
#!/bin/bash
case "$*" in *locked*) [ -e "$T/run/hypr/${HYPRLAND_INSTANCE_SIGNATURE:-x}/hyprland.lock" ] && cat $T/locked 2>/dev/null ;; *quickshell:lock*) echo "ask $*" >> $T/calls; [ -e $T/shell-locks ] && echo '{"locked": true}' > $T/locked ;; *) echo "$*" >> $T/calls ;; esac
X
cat > "$T/bin/ydotool" <<'X'
#!/bin/bash
echo "ydotool $*" >> $T/calls
X
python3 -Ic 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "$T/run/.ydotool_socket"
cat > "$T/.local/bin/nexus-qs-keeper" <<'X'
#!/bin/bash
echo revive >> $T/calls
X
cat > "$T/.local/bin/nexus-do" <<'X'
#!/bin/bash
echo "say $2" >> $T/calls
X
chmod +x "$T"/bin/* "$T"/.local/bin/*
BASH_ENV= Hyprland -c 'while :; do read -r -t 5 <> <(:); done' & echo $! >> "$T/pids"; printf '%s\nwayland-1\n' $! > "$T/run/hypr/x/hyprland.lock"
ok() { all=$((all + 1)); if eval "$2"; then good=$((good + 1)); else echo "FAIL: $1"; sed 's/^/    /' "$T/calls" "$T/.cache/nexus/lock.log" 2>/dev/null | tail -12; fi; }
busy() { local f; for f in cpu memory io; do echo "some avg10=$1.00 avg60=0.00 avg300=0.00 total=0" > "$T/psi/$f"; done; }
clean() { for p in $(tail -n +2 "$T/pids"); do kill -KILL $p 2>/dev/null; done; sed -i 2,\$d "$T/pids"; [ -n "${GP:-}" ] && { kill $GP; wait $GP; } 2>/dev/null
    rm -f "$T"/{calls,mute,bare,no-standin,slow-standin,shell-locks} "$T/.cache/nexus/lock.log"; echo '{"locked": false}' > "$T/locked"; echo open > "$T/shell-says"; busy 0; sleep 0.1; }
shell() { qs -c nexus > /dev/null 2>&1 & SP=$!; sleep 0.3; }
start() { "$G" "$@" & GP=$!; }
called() { grep -q "$1" "$T/calls" 2>/dev/null; }; said() { grep -q "$1" "$T/.cache/nexus/lock.log" 2>/dev/null; }
until_() { local i; for ((i = 0; i < $1 * 10; i++)); do eval "$2" && return 0; sleep 0.1; done; return 1; }

clean; ok "state open" '[ "$("$G" --state)" = open ]'
echo '{"locked": true}' > "$T/locked"; ok "state locked" '[ "$("$G" --state)" = locked ]'
echo > "$T/locked"; ok "no answer counts as locked" '[ "$("$G" --state)" = locked ]'
clean; shell; touch "$T/shell-locks"; echo secure > "$T/shell-says"; start
ok "the shell locks, no stand-in" 'until_ 3 "said \"locked after\"" && ! called standin'
kill -KILL $SP; ok "shell killed while locked: stand-in and a new shell" 'until_ 4 "called standin && called revive"'
echo '{"locked": false}' > "$T/locked"; "$G" --opened; ok "opened: the guard ends" 'until_ 5 "! kill -0 $GP 2>/dev/null"'; ok "the desktop comes back" 'called "^eval if NXLOCKBACK"'; ok "and no stand-in stays" '! pgrep -f "^qs -c lock-standin" >/dev/null'
clean; start; ok "no shell at Super+L: stand-in locks" 'until_ 4 "called standin && said \"locked after\""'
clean; shell; echo holding > "$T/shell-says"; start; ok "the shell does not lock: stand-in locks" 'until_ 4 "called standin && said \"locked after\""'
clean; touch "$T/no-standin"; start; ok "nothing can lock: said, and the keys are free again" 'until_ 32 "called \"say The screen is not locked\"" && called submap'
ok "it goes on trying, a late lock still counts" 'kill -0 $GP 2>/dev/null && n=$(grep -c standin "$T/calls") && until_ 20 "[ \$(grep -c standin $T/calls) -gt $n ]"'
ok "and ends in the end" 'until_ 34 "! kill -0 $GP 2>/dev/null"'
clean; shell; touch "$T/shell-locks"; echo secure > "$T/shell-says"; start; until_ 3 'said "locked after"'; touch "$T/mute"; "$G" --poke
ok "silent shell is ended, stand-in comes" 'until_ 25 "said \"no answer while locked\" && called standin && ! kill -0 $SP 2>/dev/null"'
clean; busy 80; shell; touch "$T/shell-locks"; echo secure > "$T/shell-says"; start; until_ 3 'said "locked after"'; touch "$T/mute"; "$G" --poke; sleep 14
ok "silent on a busy computer: only slow, not ended" 'kill -0 $SP 2>/dev/null && ! called standin'
rm "$T/mute"; sleep 6; ok "it answers again: goes on as before" 'kill -0 $SP 2>/dev/null && ! called standin && kill -0 $GP'
touch "$T/mute"; "$G" --poke; ok "silent for too long, busy or not: ended" 'until_ 62 "said \"no answer while locked\" && called standin"'
clean; start; until_ 5 'said "locked after"'; echo secure > "$T/shell-says"; n=$(grep -c standin "$T/calls"); shell
ok "two lock screens: both end, one starts" 'until_ 8 "said \"both end\" && ! kill -0 $SP 2>/dev/null && [ \$(grep -c standin $T/calls) -gt $n ]"'
clean; start; until_ 5 'said "locked after"'; echo waiting > "$T/shell-says"; shell; sleep 5
ok "a shell that waits leaves the stand-in alone" 'pgrep -f "^qs -c lock-standin" >/dev/null && kill -0 $SP && ! said "both end"'
ok "state: a stand-in on a locked session" '[ "$("$G" --state)" = standin ]'; mv "$T/locked" "$T/locked.away"; echo > "$T/locked"; ok "state: a stand-in, but no answer whether it is locked" '[ "$("$G" --state)" = standin-unsure ]'; mv "$T/locked.away" "$T/locked"
clean; touch "$T/slow-standin"; echo '{"locked": true}' > "$T/locked"; echo holding > "$T/shell-says"; shell; start --held; sleep 1; kill -KILL $SP; until_ 5 'said "stand-in lock"'; echo secure > "$T/shell-says"; shell
ok "a stand-in that has not asked yet goes, the shell stays" 'until_ 8 "! pgrep -f \"^qs -c lock-standin\" >/dev/null" && sleep 2 && kill -0 $SP && ! said "both end"'
clean; shell; touch "$T/shell-locks" "$T/bare"; echo holding > "$T/shell-says"; start
ok "locked but not covered: windows away" 'until_ 5 "called \"^eval if NXLOCKAWAY\""'
clean; shell; touch "$T/shell-locks" "$T/bare"; echo holding > "$T/shell-says"; start
ok "a lock that never gets a picture: ended, stand-in" 'until_ 25 "called standin && ! kill -0 $SP 2>/dev/null"'
clean; shell; touch "$T/shell-locks"; echo secure > "$T/shell-says"; start; until_ 3 'said "locked after"'
ok "idle: the keys are taken with the request, and given to the lock screen" 'grep -v ^ydotool "$T/calls" | head -1 | grep -q NXGRAB && until_ 3 "called submap"'
: > "$T/calls"; for m in "" --cover; do "$G" $m & wait $!; done
ok "idle or suspend while it is locked: the password field keeps the keys" '! called NXGRAB'
clean; start; ok "no shell: keys held by the on-screen keyboard are let go all the same" 'until_ 3 "called \"^ydotool key .* 42:0 .* 54:0 \"" && ! grep -q "^ydotool.*:1" "$T/calls"'
clean; shell; touch "$T/shell-locks"; echo secure > "$T/shell-says"; start; until_ 3 'said "locked after"'; "$G" & G2=$!; sleep 1.2 # the key bind and the shell both start one
rm "$T/shell-locks"; echo '{"locked": false}' > "$T/locked"; "$G" --opened
ok "opened while a second request waits: it does not lock again" 'until_ 6 "! kill -0 $G2 2>/dev/null"; sleep 3; ! called standin && grep -q false "$T/locked" && ! pgrep -f "^bash $G" >/dev/null'; kill $G2 2>/dev/null
clean; shell; touch "$T/shell-locks"; echo secure > "$T/shell-says"; start; until_ 3 'said "locked after"'; "$G" & G2=$!; sleep 0.6; read -r O < "$T/pids"; mv "$T/run/hypr/x" "$T/run/hypr/old"; echo > "$T/locked"; kill -KILL $O $SP; sleep 0.5
BASH_ENV= Hyprland -c 'while :; do read -r -t 5 <> <(:); done' & N=$!; sed -i "1s/.*/$N/" "$T/pids"; mkdir "$T/run/hypr/x"; printf '%s\nwayland-1\n' $N > "$T/run/hypr/x/hyprland.lock"; echo '{"locked": true}' > "$T/locked"; rm "$T/shell-locks"
until_ 6 'called standin'; echo '{"locked": false}' > "$T/locked"; pkill -KILL -f "^qs -c lock-standin"; n=$(grep -c standin "$T/calls"); "$G" --opened
ok "Hyprland died with a second request waiting: opened once is open" 'until_ 9 "! kill -0 $G2 2>/dev/null && ! kill -0 $GP 2>/dev/null"; sleep 1; grep -q false "$T/locked" && [ $(grep -c standin "$T/calls") = $n ]'; kill $G2 2>/dev/null
clean; shell; touch "$T/shell-locks"; echo secure > "$T/shell-says"; start; until_ 3 'said "locked after"'; "$G" & G2=$!; sleep 1; kill -KILL $GP $SP; rm "$T/shell-locks"; read -r O < "$T/pids"; mv "$T/run/hypr/x" "$T/run/hypr/old2"; echo > "$T/locked"; kill -KILL $O; wait $O 2>/dev/null; echo '{"locked": false}' > "$T/locked" # (gone, not a zombie that seems to run)
BASH_ENV= Hyprland -c 'while :; do read -r -t 5 <> <(:); done' & N=$!; sed -i "1s/.*/$N/" "$T/pids"; mkdir "$T/run/hypr/y"; printf '%s\nwayland-1\n' $N > "$T/run/hypr/y/hyprland.lock"
ok "the guard and Hyprland both die with a second request waiting: that one locks" 'until_ 6 "grep -q true $T/locked && called standin"'; kill $G2 2>/dev/null
ok "never an unlock command" '! grep -rqiE "clear_crashed|SIGUSR1|-USR1|unlock-session" "$G"'
clean; echo "guard: $good of $all"; [ $good = $all ]
