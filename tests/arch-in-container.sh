#!/bin/bash
# Run INSIDE a throwaway Arch container as a normal user with passwordless sudo; /src is the repository (tests/arch-container.sh does this).
# Clone, refusals, check, dry run, install, install again, update, doctor, uninstall: the home folder must end up as it began.
. "$(dirname "$(readlink -f "$0")")/sandbox.sh" || exit 99      # this script changes the home folder: only in its own container
set -u; cd ~ || exit 1; T=/tmp/nx; mkdir -p $T; bad=0
ok() { if "$@"; then echo "PASS: $m"; else echo "FAIL: $m"; bad=1; fi; }
snap() { find . -mindepth 1 \( -path ./.cache -o -path ./nexusos -o -name 'nexusos-removed-*' \) -prune -o -printf '%y %m %p %l\n' | sort
         find . \( -path ./.cache -o -path ./nexusos -o -name 'nexusos-removed-*' \) -prune -o -type f -print0 | sort -z | xargs -0 sha256sum; }
etc() { sudo find /etc -type f -exec sha256sum {} + | sort -k2; }
# files in /etc that no package owns and that were not there before (made by package scripts or by the installer)
unowned() { sudo find /etc -type f | sort | comm -23 - <(cut -c67- $T/etc0) | while read -r f; do pacman -Qo "$f" >/dev/null 2>&1 || echo "$f"; done; }

m="clone"; ok git clone -q file:///src nexusos; [ $bad = 0 ] || exit 1; I=~/nexusos/install.sh
# files a user might already have
mkdir -p .config/hypr/custom .config/kitty .config/fish .local/bin .config/nexusos/my
echo '-- mine' > .config/hypr/hyprland.lua; echo 'font_size 9' > .config/kitty/kitty.conf; ln -s /etc/hostname .config/starship.toml
echo hi > .config/hypr/custom/mine.lua; printf '#!/bin/sh\n' > .local/bin/mytool; chmod 700 .local/bin/mytool; echo '-- my key' > .config/nexusos/my/hyprland.lua
snap > $T/before; etc > $T/etc0; pacman -Qq > $T/pk0
m="the lists to compare with are not empty"; ok test -s $T/before -a -s $T/etc0 -a -s $T/pk0 -a "$(grep -c "^[0-9a-f]\{64\} " $T/before)" -gt 0
same() { snap > $T/a; etc > $T/e; pacman -Qq > $T/p; ok test -z "$(diff $T/before $T/a; diff $T/etc0 $T/e; diff $T/pk0 $T/p)"; }

for x in 'debian ' 'fedora rhel' 'nixos '; do
    set -- $x; printf 'ID=%s\nID_LIKE="%s"\nPRETTY_NAME=x\n' "$1" "${2:-}" > $T/osr
    out=$(NEXUS_OS_RELEASE=$T/osr $I --yes 2>&1 < /dev/null); rc=$?; m="refused on '$x'"; ok test $rc = 1 -a "$(grep -c . <<<"$out")" = 1
done
m="refused as root"; sudo $I --yes > $T/root.log 2>&1; ok test $? = 1
$I check > $T/check.log 2>&1; rc=$?; cat $T/check.log; m="check: exit 0"; ok test $rc = 0
printf 'extra_app=no\n' > $T/bad; $I --yes --preset $T/bad > $T/p.log 2>&1 < /dev/null; rc=$?; m="unknown choice in a preset is refused"; ok test $rc = 1
$I --dry-run > $T/dry.log 2>&1; rc=$?; m="dry run: exit 0"; ok test $rc = 0; m="... and nothing changed so far"; same
{ for l in 3 "" n; do printf '%s\n' "$l"; sleep 1; done; sleep 20; } | timeout 60 script -qec "$I" /dev/null > $T/q.log 2>&1
m="menu: a choice can be switched off"; ok grep -q '3  \[ \] More apps' $T/q.log; m="'no' to the plan stops and changes nothing"; same

s=$SECONDS; $I --yes < /dev/null > $T/i1.log 2>&1; rc=$?; m="install: exit 0, nothing missing ($((SECONDS - s)) s)"; ok test $rc = 0
[ $rc = 0 ] || { tail -30 $T/i1.log; [ $rc = 2 ] || exit 1; }
m="no step reported a problem"; grep -E 'could not|did not build|skipping optional|neutral:' $T/i1.log > $T/pr; ok test ! -s $T/pr; cat $T/pr
m="old files backed up"; ok test "$(cat .local/state/nexusos-installer/backup/.config/hypr/hyprland.lua)" = "-- mine"
m="own files kept"; ok test -e .config/hypr/custom/mine.lua -a -x .local/bin/mytool -a "$(cat .config/nexusos/my/hyprland.lua)" = "-- my key"
m="no path of another user"; grep -rIlE "/home/[a-z]|@HOME@" .config .local/bin .local/share/applications .local/share/nautilus-python src 2>/dev/null | xargs -r grep -nE '/home/[a-z]|@HOME@' | grep -v "/home/$USER/" > $T/paths; ok test ! -s $T/paths; head $T/paths
m="colours generated"; G=.local/state/quickshell/user/generated; ok test -s $G/material_colors.scss -a -s $G/colors.json -a -s $G/terminal/kitty-theme.conf
m="GTK 3 programs get these colours too"; c=$(grep -m1 "nx_bg #" $G/gtk-3.0.css); ok test -n "$c" -a "$(grep -m1 "nx_bg #" .config/gtk-3.0/gtk.css)" = "$c"
m="in /etc from this installer: only the rules for the on-screen keyboard and the touchpad"; unowned > $T/unowned; ok test "$(grep -iE 'nexus|greetd|sshd|NetworkManager' $T/unowned | sort | tr '\n' ' ')" = "/etc/udev/rules.d/70-nexusos-uinput.rules /etc/udev/rules.d/71-nexusos-touchpad.rules "; sed 's/^/      made by packages: /' $T/unowned
m="no service enabled by the installer"; ok test -z "$(sudo find /etc/systemd -newer $T/before -name '*nexus*')"
m="Hyprland accepts the config, all shell configs load"; ~/nexusos/ubuntu/tests/check-config.sh > $T/cc.log 2>&1; rc=$?; ok test $rc = 0; sed 's/^/      /' $T/cc.log
m="helpers start"; ok .local/bin/nexus-session status; ok .local/bin/nexus-reminder list

echo '-- my change' >> .config/hypr/custom/general.lua
sudo sh -c 'cd /src && echo "-- a new version" >> home/.config/hypr/custom/general.lua && echo "# new" >> home/.config/hypr/hypridle.conf && git add -A && git -c user.name=t -c user.email=t@example.com commit -qam new'
printf 'wallpapers=yes\n' > $T/wp; mkdir -p Pictures/Wallpapers/mine; W=Pictures/Wallpapers/nexusos; P=$(ls $W | head -1); Q=$(ls $W | tail -1); rm $W/$Q; echo mine > $W/$P
s=$SECONDS; $I update --yes --preset $T/wp < /dev/null > $T/i2.log 2>&1; rc=$?; m="update: exit 0, my change kept ($((SECONDS - s)) s)"; ok test $rc = 0 -a "$(tail -1 .config/hypr/custom/general.lua)" = "-- my change"
[ $rc = 0 ] || tail $T/i2.log
m="... the new version of that file is set aside, another file is updated"
ok test "$(tail -1 .local/state/nexusos-installer/new/.config/hypr/custom/general.lua)" = "-- a new version" -a "$(tail -1 .config/hypr/hypridle.conf)" = "# new"
m="... a missing setup wallpaper is downloaded, mine with the same name kept"; ok test -s "$W/$Q" -a "$(cat "$W/$P")" = mine; rm "$W/$P"
m="... the plugins are marked as built for this Hyprland"; ok test "$(cat .local/lib/hypr/.built-for)" = "$(pacman -Q hyprland | cut -d' ' -f2)"
m="... the backup is still the first one"; ok test "$(cat .local/state/nexusos-installer/backup/.config/hypr/hyprland.lua)" = "-- mine"
$I --yes < /dev/null > $T/i3.log 2>&1; m="install again: nothing to add"; ok grep -q 'packages: nothing to add' $T/i3.log; grep '^files:' $T/i3.log
$I doctor > $T/doc.log 2>&1; m="doctor: exit 0"; ok test $? = 0
$I back > $T/bk.log 2>&1; rc=$?; m="back: the version before, my change kept"
ok test $rc = 0 -a "$(tail -1 .config/hypr/hypridle.conf)" != "# new" -a "$(tail -1 .config/hypr/custom/general.lua)" = "-- my change"; [ $rc = 0 ] || tail $T/bk.log
$I back > $T/bk.log 2>&1; rc=$?; m="back once more: the newer version again"; ok test $rc = 0 -a "$(tail -1 .config/hypr/hypridle.conf)" = "# new"
echo 'something_newer=yes' >> .local/state/nexusos-installer/choices; $I doctor > $T/doc.log 2>&1; m="notes with a choice this version does not know: still works"; ok test $? = 0
for bad_list in '{"files' ''; do printf %s "$bad_list" > .local/state/nexusos-installer/manifest.json; $I doctor > $T/doc.log 2>&1; rc=$?; m="a damaged list of files: doctor says so"; ok test $rc = 1 -a "$(grep -c 'problem:.*list of files is damaged' $T/doc.log)" = 1
    $I --yes < /dev/null > $T/i4.log 2>&1; rc=$?; m="... installing again repairs it"; ok test $rc = 0 -a "$(cat .local/state/nexusos-installer/backup/.config/hypr/hyprland.lua)" = "-- mine"; done
$I report > $T/rep.log 2>&1; rc=$?; f=$(sed -n 's/^The report is in //p' $T/rep.log); m="report: says where it is, only I can read it, my name is not in it"
ok test $rc = 0 -a "$(stat -c %a "$f")" = 600 -a "$(grep -c '^hyprland: ' "$f")" = 1 -a "$(grep -cw ada "$f")" = 0; cp "$f" $T/report.txt; rm -f "$f"
rm .local/state/quickshell/user/generated/colors.json; $I doctor > $T/doc.log 2>&1; rc=$?; m="doctor names a missing part"; ok test $rc = 1 -a "$(grep -c 'missing:.*colors.json' $T/doc.log)" = 1
[ "${KEEP:-0}" = 1 ] && exit $bad

mkdir -p .local/state/quickshell/user; echo '["buy milk"]' > .local/state/quickshell/user/todo.json
gt() { env XDG_CONFIG_HOME=$T/x GSETTINGS_BACKEND=keyfile DBUS_SESSION_BUS_ADDRESS=unix:path=/none "$@"; }    # as in a session, with settings of its own
gt gsettings set org.gnome.desktop.interface color-scheme prefer-dark; gt python3 .config/nexusos/theme/nexus-gtk3.py; th=$(gt gsettings get org.gnome.desktop.interface gtk-theme | tr -d "'")
m="in a session the colours are a GTK 3 theme"; ok test -s ".local/share/themes/$th/gtk-3.0/gtk.css" -a "${th#NexusOS-dark-}" != "$th"
snap > $T/b1; $I uninstall --dry-run > $T/ud.log 2>&1; rc=$?; snap > $T/b2; m="uninstall --dry-run changes nothing"; ok test $rc = 0 -a -z "$(diff $T/b1 $T/b2)"
m="uninstall refuses inside a session"; HYPRLAND_INSTANCE_SIGNATURE=x $I uninstall > $T/us.log 2>&1; ok test $? != 0 -a -e .config/quickshell/nexus/shell.qml
$I uninstall > $T/u.log 2>&1; rc=$?; m="uninstall: exit 0"; ok test $rc = 0; tail -3 $T/u.log | cut -c1-300
m="folders I made stay, and are empty again"; ok rmdir Pictures/Wallpapers/mine Pictures/Wallpapers Pictures
[ ! -d Downloads ] || rmdir Downloads      # the shell makes it for the download display; it stays, as people keep files there
[ ! -d .local/share/Trash ] || rmdir .local/share/Trash/files .local/share/Trash/info .local/share/Trash .local/share     # the Dock makes the empty trash, to see the first file that lands in it
snap > $T/after; m="home folder as before"; ok test -z "$(diff $T/before $T/after)"; diff $T/before $T/after | head -20
m="to-do list and my change saved aside"; ok test -n "$(grep -rl 'buy milk' nexusos-removed-*)" -a -n "$(grep -rl 'my change' nexusos-removed-*)"
exit $bad
