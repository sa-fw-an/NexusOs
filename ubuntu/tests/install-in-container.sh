#!/bin/bash
# Run INSIDE a throwaway Ubuntu container as a normal user with passwordless sudo, with the git repository at /n (tests/run-containers.sh does):
# clone, refusals, dry run, a stopped install, install, install again, update, uninstall; the home folder must end up exactly as it began.
# it changes the home folder and /etc: only in the container that run-containers.sh made
[ -e /run/nexus-test-container ] && [ -e /.dockerenv ] && [ "${HOME:-}" = /home/ada ] || { echo "This runs only in its own container (tests/run-containers.sh). Nothing was done." >&2; exit 99; }
set -u
cd ~ || exit 1; . /etc/os-release
R="$HOME/My Projects/nexusos"; I="$R/ubuntu/install-ubuntu.sh"
snap() { (cd ~ && find . -mindepth 1 \( -path ./.cache -o -path "./My Projects" -o -path ./.wget-hsts -o -path ./.sudo_as_admin_successful -o -name 'nexusos-removed-*' \) -prune -o -printf '%y %m %p %l\n' | sort; find . \( -path ./.cache -o -path "./My Projects" -o -path ./.sudo_as_admin_successful -o -name 'nexusos-removed-*' \) -prune -o -type f -print0 | sort -z | xargs -0 sha256sum); }
sys() { find /etc/apt -type f -exec sha256sum {} + | sort -k2; dpkg-query -W | sha256sum; }
ok() { if "$@"; then echo "PASS: $m"; else echo "FAIL: $m"; bad=1; fi; }; bad=0
mkdir "My Projects"; if [ "${PLAIN:-0}" = 1 ]; then m="plain copy without git"; mkdir "$R"; cp -r /n/* "$R/"; ok test ! -e "$R/.git" -a -x "$I"
else m="clone"; ok git clone -q file:///n "$R"; fi; [ $bad = 0 ] || exit 1
# files a user might already have
mkdir -p .config/hypr/custom .config/kitty .config/fish .local/bin .config/nexusos/my; echo '# my old config' > .config/hypr/hyprland.conf; echo '-- mine' > .config/hypr/hyprland.lua
echo 'font_size 9' > .config/kitty/kitty.conf; ln -s /etc/hostname .config/starship.toml; echo hi > .config/hypr/custom/mine.lua; printf '#!/bin/sh\n' > .local/bin/mytool; chmod 700 .local/bin/mytool
echo '-- my key' > .config/nexusos/my/hyprland.lua
snap > /tmp/before; sys > /tmp/sys0
m="the lists to compare with are not empty"; ok test -s /tmp/sys0 -a "$(grep -c "^[0-9a-f]\{64\} " /tmp/before)" -gt 0
ppa=(); [ "$VERSION_ID" = 26.04 ] && ppa=(--use-ppa)
TEST=${TEST:-full}; if [ "$TEST" != quick ]; then
# other systems
sudo cp -L /etc/os-release /tmp/osr; sudo rm /etc/os-release
for x in 'debian 13' 'ubuntu 24.04' 'ubuntu 25.10' 'ubuntu 27.10' 'linuxmint 23' 'arch '; do
    printf 'ID=%s\nVERSION_ID="%s"\nID_LIKE="ubuntu debian"\nPRETTY_NAME=x\n' $x '' | sudo tee /etc/os-release >/dev/null
    out=$("$I" --yes --use-ppa 2>&1 < /dev/null); rc=$?; m="refused on '$x': one line, exit 1"; ok test $rc = 1 -a "$(grep -c . <<<"$out")" = 1
done; sudo cp /tmp/osr /etc/os-release
snap > /tmp/a; sys > /tmp/sys1; m="refusals changed nothing"; ok test -z "$(diff /tmp/before /tmp/a; diff /tmp/sys0 /tmp/sys1)"
if [ "$VERSION_ID" = 26.04 ]; then
    "$I" --yes < /dev/null > /tmp/noppa.log 2>&1; rc=$?; snap > /tmp/a; sys > /tmp/sys1
    m="26.04: --yes alone stops and adds no package source"; ok test $rc = 1 -a -z "$(diff /tmp/before /tmp/a; diff /tmp/sys0 /tmp/sys1)"
fi
# the questions, answered on a terminal of its own (then "n" until it ends: sudo swallows what is typed while it works)
answer() { { for l in "$@"; do printf '%s\n' "$l"; sleep 1; done; for _ in $(seq 60); do sleep 2; echo n 2>/dev/null || break; done; } | timeout 130 script -qec "'$I'" /dev/null > /tmp/q.log 2>&1; }
same() { snap > /tmp/a; sys > /tmp/sys1; ok test -z "$(diff /tmp/before /tmp/a; diff /tmp/sys0 /tmp/sys1)"; }
if [ "$VERSION_ID" = 26.04 ]; then
    answer 3 "" n; m="menu: a choice can be switched off"; ok grep -q '3  \[ \] More apps' /tmp/q.log
    m="26.04: 'no' to the PPA stops"; ok grep -q 'cannot run on Ubuntu 26.04' /tmp/q.log; m="... and changes nothing"; same
    answer "" y; m="26.04: 'yes' to the PPA, then 'no' to the plan stops"; ok grep -q 'nothing was changed' /tmp/q.log; m="... and takes the PPA out again"; same
else
    n=3; [ "$VERSION_ID" != 26.10 ] || n=2 # the title bars are not offered there
    answer $n "" n n; m="menu: a choice can be switched off"; ok grep -q "$n  \[ \] More apps" /tmp/q.log
    m="'no' to the plan stops"; ok grep -q 'nothing was changed' /tmp/q.log; m="... and changes nothing"; same
fi
[ "$TEST" != questions ] || exit $bad
printf 'bluetooth=no # none here\nextra_apps = no\n' > /tmp/good; printf 'extra_app=no\n' > /tmp/bad
"$I" --dry-run "${ppa[@]}" --preset /tmp/good > /tmp/p.log 2>&1; m="preset is used"; ok test $? = 0 -a "$(grep -cE ' (bluez|mpv)( |$)' /tmp/p.log)" = 0
"$I" --yes "${ppa[@]}" --preset /tmp/bad > /tmp/p.log 2>&1 < /dev/null; rc=$?; m="preset with an unknown name is refused"; ok test $rc = 1; m="... and changes nothing"; same
sudo cp -r "$R" /tmp/clone; sudo chown -R bob /tmp/clone; sudo -u bob -H /tmp/clone/ubuntu/install-ubuntu.sh --yes "${ppa[@]}" < /dev/null > /tmp/bob.log 2>&1; rc=$?
m="a user who may not use sudo is stopped first"; ok test $rc = 1 -a -n "$(grep 'only an administrator' /tmp/bob.log)" -a -z "$(sudo find ~bob/.local ~bob/.config 2>/dev/null)"; m="... and nothing changes"; same
mv .config dots; ln -s dots .config; "$I" --yes "${ppa[@]}" < /dev/null > /tmp/link.log 2>&1; rc=$?; rm .config; mv dots .config
m="a linked ~/.config is refused before anything is installed"; ok test $rc = 1 -a -n "$(grep 'symbolic link' /tmp/link.log)"; m="... and nothing changes"; same
# killed while it downloads: uninstall must work from there, and so must a new install
"$I" --yes "${ppa[@]}" < /dev/null > /tmp/k.log 2>&1 & k=$!
until grep -q 'Downloading what apt' /tmp/k.log || ! kill -0 $k 2>/dev/null; do sleep 0.2; done; sleep 1.5; pkill -KILL -P $k; kill -KILL $k; wait $k 2>/dev/null
"$I" uninstall > /tmp/ku.log 2>&1; rc=$?; m="killed in the middle, then uninstall: exit 0"; ok test $rc = 0
snap > /tmp/a; m="... home folder as before"; ok test -z "$(diff /tmp/before /tmp/a)"; diff /tmp/before /tmp/a | head
m="... names the packages it added"; ok grep -q 'apt-get remove .*hypridle' /tmp/ku.log
fi
sys > /tmp/sys0
"$I" --dry-run "${ppa[@]}" > /tmp/dry.log 2>&1; rc=$?; snap > /tmp/a; sys > /tmp/sys1; m="dry run: exit 0 and nothing changed"; ok test "$rc" = 0 -a -z "$(diff /tmp/before /tmp/a; diff /tmp/sys0 /tmp/sys1)"
s=$SECONDS; "$I" --yes "${ppa[@]}" < /dev/null > /tmp/i1.log 2>&1; rc=$?; m="install: exit 0, nothing missing ($((SECONDS - s)) s)"; ok test "$rc" = 0
[ $rc = 0 ] || { tail -25 /tmp/i1.log; [ $rc = 2 ] || exit 1; }
m="no step reported a problem"; grep -E 'could not|did not build|skipping' /tmp/i1.log | grep -v '^invoke-rc' > /tmp/pr; ok test ! -s /tmp/pr; cat /tmp/pr
m="old files backed up"; ok test "$(cat ~/.local/state/nexusos-installer/backup/.config/hypr/hyprland.lua)" = "-- mine"
m="own files kept"; ok test -e .config/hypr/custom/mine.lua -a -x .local/bin/mytool -a "$(cat .config/nexusos/my/hyprland.lua)" = "-- my key"
m="no @HOME@ left"; ok test -z "$(grep -rl '@HOME@' .config .local/share/applications 2>/dev/null)"
G=.local/state/quickshell/user/generated; m="colours generated"; ok test -s $G/material_colors.scss -a -s $G/colors.json -a -s $G/terminal/kitty-theme.conf
m="login manager not installed without being asked"; ok test ! -e /etc/greetd
if [ "$VERSION_ID" = 26.04 ]; then
    m="PPA gives only Hyprland and its libraries"; apt-cache policy waybar | grep -A20 'Version table' > /tmp/pol; ok test "$(apt-cache policy waybar | sed -n 's/.*Candidate: //p' | grep -c ppa)" = 0
fi
m="Hyprland accepts the config, all shell configs load"; "$R/ubuntu/tests/check-config.sh" > /tmp/cc.log 2>&1; rc=$?; ok test $rc = 0; sed 's/^/      /' /tmp/cc.log
m="LocalSend: all libraries there"; ok test -x .local/bin/localsend -a -z "$(ldd "$(readlink -f .local/bin/localsend)" | grep 'not found')"
s0=$(sha256sum .profile); .local/bin/nexus-keep --on; m="nexus-keep: on"; ok test "$(.local/bin/nexus-keep --status)" = on -a "$(bash -n .profile && bash -lc 'echo fine')" = fine
.local/bin/nexus-keep --off; m="nexus-keep: off leaves .profile as it was"; ok test "$(sha256sum .profile)" = "$s0"
menu() { python3 -c 'import os, sys; sys.path.insert(0, os.path.expanduser("~/.local/share/nautilus-python/extensions")); sys.dont_write_bytecode = True; import nexusos; print(nexusos.has_snapshots(os.path.expanduser("~/doc.txt")))'; }
echo new > doc.txt; m="Previous versions: hidden without snapshots"; ok test "$(menu)" = False
mkdir -p .snapshots/1/snapshot; echo old > .snapshots/1/snapshot/doc.txt; echo '<date>2026-01-02 03:04:05</date>' > .snapshots/1/info.xml
m="... shown with them, and a copy can be restored"; ok test "$(menu)" = True -a "$(cat "$(.local/bin/nexus-versions --restore 1 doc.txt)")" = old
rm -rf .snapshots doc*.txt
m="helpers start"; ok .local/bin/nexus-session status; ok .local/bin/nexus-reminder list
[ "${TEST:-full}" = full ] || exit $bad
echo '-- my change' >> .config/hypr/custom/general.lua
P=.local/bin/nexus-pkg; $P updates > /tmp/up.log 2>&1; rc=$?; m="nexus-pkg: $($P backend) $($P tool), Hyprland $($P version hyprland), $($P count) updates (exit $rc), not busy"
ok test "$($P backend)" = ubuntu -a -n "$($P version hyprland)" -a \( $rc = 0 -o $rc = 2 \) -a "$($P is-busy > /dev/null; echo $?)" = 1
Q=.local/share/nexusos/quickshell/built-for; [ ! -e $Q ] || echo "0.3.2 qt 6.0.0" > $Q
# not "yes": script keeps everything it is sent in memory
{ for _ in $(seq 60); do echo y; sleep 5; done | timeout 1500 script -qec "bash $HOME/.local/bin/nexus-update" /dev/null; } > /tmp/nu.log 2>&1; rc=$?; m="nexus-update: exit 0, no problem reported"; ok test $rc = 0 -a -z "$(grep -E '✗|failed|could not' /tmp/nu.log)"
if [ -e $Q ]; then m="nexus-update built Quickshell again for the installed Qt"; ok test "$(cat $Q)" != "0.3.2 qt 6.0.0" -a -n "$(.local/bin/qs --version)"; fi
m="plugins are recorded as built for this Hyprland"; L=.local/lib/hypr; ok test -e $L/libhyprbars.so -a "$(cat $L/.built-for 2>/dev/null)" = "$($P version hyprland)" -o "$VERSION_ID" = 26.10
export http_proxy=http://127.0.0.1:9 https_proxy=http://127.0.0.1:9; "$I" --yes < /dev/null > /tmp/off.log 2>&1; rc=$?; unset http_proxy https_proxy
m="installing again without internet: exit 0"; ok test $rc = 0; [ $rc = 0 ] || tail /tmp/off.log
"$I" --yes --login-manager < /dev/null > /tmp/lm.log 2>&1; rc=$?; m="--login-manager: greetd is set up for a user that exists"
ok test $rc = 0 -a -e /etc/systemd/system/display-manager.service && ok id "$(sed -n 's/^user = "\(.*\)"/\1/p' /etc/greetd/config.toml)"
sudo sh -c 'cd "$1" && rm home/.config/nexusos/commands/whats-new.sh && echo "# new" >> home/.config/hypr/hypridle.conf && { [ ! -e .git ] || git commit -qam new; }' x "$([ "${PLAIN:-0}" = 1 ] && echo "$R" || echo /n)"
s=$SECONDS; "$I" update --yes < /dev/null > /tmp/i2.log 2>&1; rc=$?; m="update: exit 0, my change kept ($((SECONDS - s)) s)"; ok test "$rc" = 0 -a "$(tail -1 .config/hypr/custom/general.lua)" = "-- my change"
[ $rc = 0 ] || tail /tmp/i2.log
m="update brought the new version: a file changed, a file gone"; ok test "$(tail -1 .config/hypr/hypridle.conf)" = "# new" -a ! -e .config/nexusos/commands/whats-new.sh
m="update did not replace the backup"; ok test "$(cat ~/.local/state/nexusos-installer/backup/.config/hypr/hyprland.lua)" = "-- mine"
rm .local/bin/matugen; "$I" doctor > /tmp/doc.log 2>&1; rc=$?; m="doctor names a missing part"; ok test $rc = 1 -a "$(grep -c 'missing: the command matugen' /tmp/doc.log)" = 1
"$I" back > /tmp/bk.log 2>&1; rc=$?; m="back: the version before, my change kept"; ok test $rc = 0 -a "$(tail -1 .config/hypr/hypridle.conf)" != "# new" -a -e .config/nexusos/commands/whats-new.sh -a "$(tail -1 .config/hypr/custom/general.lua)" = "-- my change"; [ $rc = 0 ] || tail /tmp/bk.log
[ "${KEEP:-0}" = 1 ] && exit $bad
mkdir -p .local/state/quickshell/user; echo '["buy milk"]' > .local/state/quickshell/user/todo.json
snap > /tmp/b1; "$I" uninstall --dry-run > /tmp/ud.log 2>&1; rc=$?; snap > /tmp/b2; m="uninstall --dry-run changes nothing"; ok test $rc = 0 -a -z "$(diff /tmp/b1 /tmp/b2)"
"$I" uninstall > /tmp/u.log 2>&1; rc=$?
[ ! -d Downloads ] || rmdir Downloads      # the shell makes it for the download display; it stays, as people keep files there
[ ! -d .local/share/Trash ] || rmdir .local/share/Trash/files .local/share/Trash/info .local/share/Trash .local/share     # the Dock makes the empty trash, to see the first file that lands in it
snap > /tmp/after; m="uninstall: exit 0"; ok test "$rc" = 0
m="home folder identical to before"; ok test -z "$(diff /tmp/before /tmp/after)"; diff /tmp/before /tmp/after | head -20
m="to-do list saved aside"; ok grep -rq "buy milk" ~/nexusos-removed-*
m="my change saved aside"; ok grep -rq 'my change' ~/nexusos-removed-*
m="package sources as before"; ok test -z "$(diff <(find /etc/apt -type f | sort) <(awk '/ \/etc\//{print $2}' /tmp/sys0 | sort))"
grep -A1 'came from the PPA\|had these before' /tmp/u.log | cut -c1-400
exit $bad
