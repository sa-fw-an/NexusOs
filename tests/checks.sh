#!/bin/bash
# tests/checks.sh: the quick checks: syntax of every script, no secrets or personal paths, and the test suites. Changes nothing.
# Needs bash, python3, node, lua (luac), git and qt6-declarative. About a minute.
set -u
cd "$(dirname "$(readlink -f "$0")")/.." || exit 1
# the files come from git: without it every check would pass over an empty list
git ls-files --error-unmatch install.sh >/dev/null 2>&1 || { echo "checks failed: this folder is not a git clone (or git is missing), nothing was checked" >&2; exit 1; }
bad=0; fail() { echo "FAIL  $1"; [ -z "${2:-}" ] || printf '%s\n' "$2" | head -20 | sed 's/^/        /'; bad=1; }
check() { local n=$1 out; shift; out=$("$@" 2>&1) && echo "ok    $n" || fail "$n" "$out"; }
list() { git ls-files -z -- . ':!home/.local/share/icons'; }
of_kind() { # PATTERN: files whose first line matches it
    list | while IFS= read -r -d '' f; do [ -f "$f" ] && [ ! -L "$f" ] && head -c 200 "$f" 2>/dev/null | tr -d '\0' | head -1 | grep -qE "$1" && printf '%s\0' "$f"; done; }

none() { local out rc; out=$("$@"); rc=$?; [ -z "$out" ] || printf '%s\n' "$out"; [ $rc = 1 ]; }      # git grep: 1 = nothing found; more is an error, which is no pass

bash_syntax() { local rc=0 f; while IFS= read -r -d '' f; do sed '/^### DATA ###$/,$d' "$f" | bash -n || { echo "$f"; rc=1; }; done < <({ of_kind '^#!.*\b(ba)?sh\b *$|^#!.*/(env )?bash\b'; git ls-files -z -- '*.sh'; } | sort -zu); return $rc; }
python_syntax() { local rc=0 f; while IFS= read -r -d '' f; do python3 -c 'import ast,sys; ast.parse(open(sys.argv[1], encoding="utf-8").read(), sys.argv[1])' "$f" || rc=1; done < <(git ls-files -z -- '*.py'; of_kind '^#!.*python'); return $rc; }
lua_syntax() { local c; c=$(command -v luac || command -v luac5.4) || { echo "luac is missing"; return 1; }; git ls-files -z -- '*.lua' | xargs -0 -r -n1 "$c" -p; }
json_syntax() { local rc=0 f; while IFS= read -r -d '' f; do python3 -c 'import json,sys; json.load(open(sys.argv[1], encoding="utf-8"))' "$f" || { echo "$f"; rc=1; }; done < <(git ls-files -z -- '*.json'); return $rc; }
no_secrets() { none git grep -nIE -e '-----BEGIN [A-Z ]*PRIVATE KEY-----' -e '\b(gh[pousr]_[A-Za-z0-9]{36}|github_pat_[A-Za-z0-9_]{60,}|sk-[A-Za-z0-9_-]{32,}|gsk_[A-Za-z0-9]{40,}|AIza[A-Za-z0-9_-]{35}|AKIA[A-Z0-9]{16}|xox[bpars]-[A-Za-z0-9-]{20,})\b'; }
no_home() { local out; out=$(git grep -nIoE '/(home|Users)/[A-Za-z][A-Za-z0-9_.-]+/' -- . ':!home/.local/share/icons' ':!tests' ':!ubuntu/tests'); [ $? -le 1 ] || return 1; ! grep -vE ':/(home|Users)/(user|ada|you|name|someone)/$' <<< "$out" | grep .; }
every_file_listed() { # a file under home/ on none of the lists would reach nobody, without a word
    local out; out=$(git ls-files -co --exclude-standard -- home | sed 's|^home/||' | awk 'NR == FNR { if ($0 !~ /^(#|$)/) { sub(/\/$/, ""); l[$0] = 1 }; next }
        { p = $0; while (1) { if (p in l) next; if (!sub(/\/[^\/]*$/, "", p)) break }; print }' <(cat ubuntu/overlay/payload.txt packages/files.txt packages/repo-only.txt) -) || return 1
    [ -z "$out" ] || { echo "on none of the lists (ubuntu/overlay/payload.txt, packages/files.txt, packages/repo-only.txt):"; echo "$out"; return 1; }; }

check "shell syntax" bash_syntax
check "python syntax" python_syntax
check "lua syntax" lua_syntax
check "json syntax" json_syntax
check "no keys" no_secrets
check "no personal paths" no_home
check "every file is on a list" every_file_listed
check "installer: list of files" python3 ubuntu/tests/files-test.py
check "installer: report" python3 tests/report-test.py
bash home/.config/nexusos/tests/run.sh home/.config/quickshell || bad=1
[ $bad = 0 ] && echo "checks passed" || { echo "checks failed"; exit 1; }
