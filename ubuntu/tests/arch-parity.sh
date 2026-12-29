#!/bin/bash
# For changes to the package commands in home/: runs the old and the new version as on Arch, with fake pacman/yay/sudo/checkupdates/pkexec that only record how
# they were called, and compares calls, output and exit codes. Usage: arch-parity.sh OLD_HOME NEW_HOME
set -u
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
# work on copies only: nexus-update runs make and installs plugins in the home folder it is given
for h in o p; do
    s=$1; [ $h = o ] || s=$2; mkdir -p "$W/$h/src/nexus-hyprplugins" "$W/$h/.local/lib/hypr"; touch "$W/$h/.local/lib/hypr/libhyprbars.so"
    (cd "$s" && cp -r --parents .config/quickshell/nexus .config/nexusos/commands .config/nexusos/config.json .local/bin/nexus-update "$W/$h/")
    for q in hyprbars snapdrag xdgminimize shakecursor; do mkdir "$W/$h/src/nexus-hyprplugins/$q"; printf 'all:\n\ttouch %s.so\nclean:\n\trm -f %s.so\n' $q $q > "$W/$h/src/nexus-hyprplugins/$q/Makefile"; done
done
for h in o p; do s=$1; [ $h = o ] || s=$2; [ ! -e "$s/.local/bin/nexus-pkg" ] || cp "$s/.local/bin/nexus-pkg" "$W/$h/.local/bin/"; done; O=$W/o; P=$W/p
mkdir -p "$W/bin"
printf 'ID=arch\nNAME="Arch Linux"\n' > "$W/os-release"; export NEXUS_OS_RELEASE="$W/os-release"
cat > "$W/bin/rec" <<'R'
#!/bin/bash
n=${0##*/}; echo "$n $*" >> "$REC"
[ "$n" = sudo ] || [ "$n" = pkexec ] && exec "$@"
case "$n $1" in
  "checkupdates "*) printf '%s' "${CU_OUT:-}"; exit "${CU_RC:-0}" ;;
  "yay -Qua") echo "aurpkg 1-1 -> 2-1" ;;
  "yay -Sua") exit "${YAY_RC:-0}" ;;
  "pacman -Q") c=$(cat "$REC.n" 2>/dev/null || echo 0); echo $((c+1)) > "$REC.n"; [ "$c" -ge 2 ] && [ -n "${BUMP:-}" ] && echo "$2 9.9-1" || echo "$2 0.57.2-1" ;;
  "pacman -Syu") exit "${SYU_RC:-0}" ;;
  "pacman -Slq") printf 'zsh\nabc\nabc\n' ;;
  "pacman -Qqe") printf 'foo\nbar\n' ;;
esac
R
chmod +x "$W/bin/rec"; for c in pacman yay sudo pkexec checkupdates pidof; do ln -s rec "$W/bin/$c"; done
# fzf: run the preview for the first line, then pick everything
cat > "$W/bin/fzf" <<'R'
#!/bin/bash
i=$(cat); while [ $# -gt 0 ]; do [ "$1" = --preview ] && pv=$2; shift; done
sh -c "${pv//\{1\}/$(head -1 <<<"$i")}" >/dev/null; echo "$i"
R
printf '#!/bin/bash\n[ "$*" = "" ]\n' > "$W/bin/true2"; chmod +x "$W/bin/"*
export PATH="$W/bin:$PATH"; fail=0
one() { # label home cmd...
    export REC="$W/rec.$1"; rm -f "$REC" "$REC.n"; : > "$REC"; shift
    HOME=$1; export HOME; shift
    # a terminal of its own (script): "xargs -o" in the app commands opens /dev/tty
    local c; printf -v c '%q ' "$@"; script -qec "$c" /dev/null < /dev/null > "$REC.out" 2>&1; echo "rc=$?" >> "$REC.out"
}
cmp2() { # name, original command, patched command
    one a "$O" bash -c "$2"; one b "$P" bash -c "$3"
    sed -i "s#$O#HOME#g" "$W/rec.a.out"; sed -i "s#$P#HOME#g" "$W/rec.b.out"
    if diff "$W/rec.a" "$W/rec.b" && diff "$W/rec.a.out" "$W/rec.b.out"; then echo "same: $1 [$(paste -sd';' "$W/rec.a" | cut -c1-110)]"; else echo "DIFFERENT: $1"; fail=1; fi
}
U='"$HOME/.local/bin/nexus-update"'; K='"$HOME/.local/bin/nexus-pkg"'
cmp2 "nexus-update, nothing new" "bash $U" "bash $U"
cmp2 "nexus-update --aur" "bash $U --aur" "bash $U --aur"
export YAY_RC=1; cmp2 "nexus-update --aur, yay fails" "bash $U --aur" "bash $U --aur"; unset YAY_RC
export SYU_RC=1; cmp2 "nexus-update, pacman fails" "bash $U" "bash $U"; unset SYU_RC
export BUMP=1; cmp2 "nexus-update, versions changed" "bash $U" "bash $U"; unset BUMP
for c in install uninstall; do cmp2 "$c-app" "bash \$HOME/.config/nexusos/commands/$c-app.sh" "bash \$HOME/.config/nexusos/commands/$c-app.sh"; done
# commands embedded in QML: taken from the files themselves
qml() { python3 -I - "$1" "$2" <<'PY'
import re,sys
t=open(sys.argv[1]+'/.config/quickshell/nexus/'+sys.argv[2].split('|')[0]).read(); k=sys.argv[2].split('|')[1]
i=t.index(k); m=re.search(r'command: (\[.*\])',t[i:]); print(eval(m.group(1))[-1] if 'bash' in m.group(1) else ' '.join(eval(m.group(1))))
PY
}
SW="services/SessionWarnings.qml|id: detectPackageManagerProc"; UP="services/Updates.qml|id: checkUpdatesProc"
cmp2 "is-busy" "$(qml "$O" "$SW")" "$(qml "$P" "$SW")"
for s in "0|a 1 -> 2" "2|" "1|"; do
    export CU_RC=${s%%|*} CU_OUT=${s#*|} XDG_CACHE_HOME="$W/cache"
    rm -rf "$W/cache"; one a "$O" bash -c "$(qml "$O" "$UP")"; rm -rf "$W/cache"; one b "$P" bash -c "$(qml "$P" "$UP")"
    if diff "$W/rec.a" "$W/rec.b" && diff "$W/rec.a.out" "$W/rec.b.out"; then echo "same: update badge, checkupdates exit $CU_RC [$(paste -sd' ' "$W/rec.a.out")]"; else echo "DIFFERENT: badge $CU_RC"; fail=1; fi
done
pg() { python3 -I -c "import re,sys; t=open(sys.argv[1]).read(); print(re.search(r\"runner\.run\(\[\\\"bash\\\", \\\"-c\\\", '((?:P=|checkupdates).*?exit 0)'\",t).group(1))" "$1/.config/quickshell/nexus/modules/settings/UpdatesConfig.qml"; }
export CU_RC=0 CU_OUT=$'a 1 -> 2\n'
cmp2 "Updates page check, AUR on" "set -- 1; $(pg "$O")" "set -- 1; $(pg "$P")"
cmp2 "Updates page check, AUR off" "set -- 0; $(pg "$O")" "set -- 0; $(pg "$P")"
cmp2 "the graphical update" "pkexec pacman -Syu --noconfirm --noprogressbar" "$K upgrade --gui"
exit $fail
