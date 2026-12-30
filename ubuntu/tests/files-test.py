#!/usr/bin/env python3
"""tests/files-test.py: lib/files.py on small made-up trees in a temporary folder (needs nothing, takes about ten seconds).
Install, update, stop in the middle, go back, uninstall: a home folder with your own files must come back exactly."""
import os, shutil, subprocess, sys, tempfile

F = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../lib/files.py")
W = tempfile.mkdtemp(); bad = 0
H, S = W + "/home of ada", W + "/home of ada/.local/state/nx"

def write(root, files):
    for r, text in files.items():
        p = os.path.join(root, r); os.makedirs(os.path.dirname(p), exist_ok=True)
        if text.startswith("->"): os.symlink(text[2:], p)
        else:
            with open(p, "w") as h: h.write(text)
def snap(root, skip=()):
    out = {}
    for d, dirs, files in os.walk(root):
        dirs[:] = [x for x in dirs if os.path.join(d, x) not in skip and not x.startswith("nexusos-removed")]
        for x in dirs + files:
            p = os.path.join(d, x)
            out[os.path.relpath(p, root)] = "->" + os.readlink(p) if os.path.islink(p) else "dir" if os.path.isdir(p) else open(p).read()
    return out
def tree(files):
    t = tempfile.mkdtemp(dir=W); write(t, files); return t
def run(*a, stop=None):
    """stop=N: the process ends without a word (as by a power cut) before it replaces its Nth file."""
    code = [F, *a] if stop is None else ["-c", "import os,sys;n=[0];f=os.replace\ndef g(a,b):\n n[0]+=1\n if n[0]==%d: os._exit(9)\n f(a,b)\nos.replace=g;sys.argv=sys.argv[1:];exec(open(sys.argv[0]).read())" % stop, F, *a]
    return subprocess.run([sys.executable, *code], capture_output=True, text=True)
def install(t, *more, **k): return run("install", t, H, S, *more, **k)
def ok(name, cond, extra=""):
    global bad
    print(("PASS: " if cond else "FAIL: ") + name); bad |= not cond
    if not cond: print(extra)
def fresh():
    shutil.rmtree(H, ignore_errors=True); write(H, YOURS); return snap(H)
def uninstall_gives(before, name):
    p = run("uninstall", H, S); now = snap(H); now = {k: v for k, v in now.items() if k not in (".local", ".local/state")}
    ok(name, p.returncode == 0 and now == before, p.stderr + str(set(now.items()) ^ set(before.items())))

YOURS = {".config/a.conf": "mine", ".config/keep.txt": "k", ".config/star": "->/etc/hostname"}
V1 = tree({".config/a.conf": "one", ".config/b.conf": "b @HOME@/x", ".config/star": "star", ".config/old/gone.conf": "x", ".config/old/edited.conf": "x",
           "icons/big": "->small", "icons/small/i.svg": "i", "flip/f": "1"})
V2 = tree({".config/a.conf": "two", ".config/b.conf": "b @HOME@/x", ".config/star": "star", "icons/big/i.svg": "I", "icons/small/i.svg": "i", "flip": "a file now"})

b = fresh(); install(V1)
ok("install: @HOME@ filled in, your files backed up", open(H + "/.config/b.conf").read() == f"b {H}/x" and open(S + "/backup/.config/a.conf").read() == "mine")
one = snap(H, (S,)); p = install(V1); ok("the same version again changes nothing", snap(H, (S,)) == one and " 0 new, 0 updated" in p.stdout, p.stdout)
open(H + "/.config/b.conf", "a").write(" my change"); open(H + "/.config/old/edited.conf", "a").write(" my change")
p = install(V1); ok("a file you changed is not reported while there is no newer version", "kept as you changed" not in p.stdout, p.stdout)
p = install(V2, "--dry-run"); ok("dry run of an update changes nothing", p.returncode == 0 and "my change" in open(H + "/.config/b.conf").read() and os.path.islink(H + "/icons/big"), p.stderr)
p = install(V2)
ok("update: new contents, link turned folder, folder turned file", p.returncode == 0 and open(H + "/.config/a.conf").read() == "two" and not os.path.islink(H + "/icons/big")
   and open(H + "/icons/big/i.svg").read() == "I" and open(H + "/flip").read() == "a file now" and open(H + "/icons/small/i.svg").read() == "i", p.stdout + p.stderr)
ok("update: a file that is no longer shipped goes, unless you changed it", not os.path.exists(H + "/.config/old/gone.conf") and os.path.exists(H + "/.config/old/edited.conf"))
uninstall_gives(b, "uninstall: as before")
saved = [d for d in os.listdir(H) if d.startswith("nexusos-removed")]
ok("your changes are saved aside", len(saved) == 1 and "my change" in open(f"{H}/{saved[0]}/.config/b.conf").read() and "my change" in open(f"{H}/{saved[0]}/.config/old/edited.conf").read())

for v1, v2, name in ((None, V1, "first install"), (V1, V2, "update")):
    stop = 0
    while True:
        stop += 1; b = fresh()
        if v1: install(v1)
        p = install(v2, stop=stop)
        if p.returncode != 9: ok(f"{name}, not stopped: exit 0", p.returncode == 0, p.stderr); break
        q = install(v2); now = snap(H, (S,)); left = [k for k in now if k.endswith("-tmp")]
        good = q.returncode == 0 and "kept as you changed" not in q.stdout and open(H + "/.config/a.conf").read() == open(v2 + "/.config/a.conf").read() and not left
        r = run("uninstall", H, S); now = {k: v for k, v in snap(H).items() if k not in (".local", ".local/state")}
        if not good or now != b: ok(f"{name} stopped at step {stop}, run again, uninstall", False, q.stdout + q.stderr + r.stderr + str(set(now.items()) ^ set(b.items())))
        b = fresh()
        if v1: install(v1)
        install(v2, stop=stop); r = run("uninstall", H, S); now = {k: v for k, v in snap(H).items() if k not in (".local", ".local/state")}
        if now != b or any(d.startswith("nexusos-removed") for d in os.listdir(H)): ok(f"{name} stopped at step {stop}, then uninstall", False, r.stderr + str(set(now.items()) ^ set(b.items())) + str(os.listdir(H)))
    ok(f"{name} stopped at each of {stop - 1} steps: running again or uninstalling is clean", not bad)

V3 = tree({".config/a.conf": "two", ".config/b.conf": "b @HOME@/x", ".config/star": "star"})
# the installer's list of files: cut off, empty or gone
def bad_list(*texts): # manifest.json, manifest.json.old: a text, None = as it is, "" = empty, False = gone
    for f, text in zip(("manifest.json", "manifest.json.old"), texts):
        if text is False: os.path.exists(f"{S}/{f}") and os.remove(f"{S}/{f}")
        elif text is not None: open(f"{S}/{f}", "w").write(text)
def mine(): return open(S + "/backup/.config/a.conf").read()
for name, texts in (("cut off", ('{"files": {"a',)), ("empty", ("",)), ("of the wrong kind", ("[]",)), ("gone", (False,)), ("and the one before it damaged", ("", "")), ("and the one before it gone", ("{", False)), ("both gone", (False, False))):
    b = fresh(); install(V1); open(H + "/.config/b.conf", "a").write(" my change"); bad_list(*texts)
    p = install(V1); q = install(V3)
    ok(f"list {name}: update works, your old files and your change stay", p.returncode == q.returncode == 0 and mine() == "mine" and open(H + "/.config/a.conf").read() == "two" and
       ("my change" in open(H + "/.config/b.conf").read() or "my change" in open(S + "/backup/.config/b.conf").read()), p.stdout + p.stderr + q.stderr)
    b = fresh(); install(V1); bad_list(*texts); p = run("uninstall", H, S)
    if p.returncode: ok(f"list {name}: uninstall says what to do and changes nothing", "Run the installer once more" in p.stderr and mine() == "mine" and open(H + "/.config/a.conf").read() == "one", p.stderr); install(V1)
    p = run("uninstall", H, S)
    ok(f"list {name}: your old file comes back", open(H + "/.config/a.conf").read() == "mine", p.stderr)

# the way back
def same_as(one, name, p): now = {k: v for k, v in snap(H, (S,)).items() if v != "dir"}; ok(name, p.returncode == 0 and now == one, p.stdout + p.stderr + str(set(now.items()) ^ set(one.items())))
def version(v, change=False):
    fresh(); install(v)
    if change: open(H + "/.config/b.conf", "a").write(" my change"); open(H + "/mine.txt", "w").write("x")
    return {k: v for k, v in snap(H, (S,)).items() if v != "dir"}
p = (fresh(), install(V1), run("back", H, S))[2]; ok("back without an earlier version: says so", p.returncode == 1 and "Nothing was changed" in p.stderr, p.stdout + p.stderr)
for change in (False, True):
    two = version(V2, change); one = version(V1, change); install(V2); install(V2)
    p = run("back", H, S, "--dry-run"); ok("back, dry run: nothing changed", p.returncode == 0 and open(H + "/.config/a.conf").read() == "two", p.stderr)
    same_as(one, f"back after an update (own changes: {change})", run("back", H, S)); same_as(two, "and forward again", run("back", H, S))
    install(V1); same_as(one, "an update after that", install(V1))
stop = 0
while True: # half an update is undone as well, also when "back" itself is stopped
    stop += 1; one = version(V1, True)
    if install(V2, stop=stop).returncode != 9: break
    if not os.path.isdir(S + "/previous"): continue      # stopped before anything was changed
    same_as(one, f"update stopped at step {stop}, then back", run("back", H, S))
    n = 0
    while True:
        n += 1; version(V1, True); install(V2, stop=stop)
        if run("back", H, S, stop=n).returncode != 9: break
        p = run("back", H, S)
        if p.returncode and not os.path.isdir(S + "/going-back"): install(V1)
        same_as(one, f"update stopped at step {stop}, back stopped at step {n}, back again", p) if n % 3 == 0 else None
ok("half an update was undone at several steps", stop > 5)

# no room: said before anything is written
code = "import shutil,sys;u=shutil.disk_usage\nshutil.disk_usage=lambda p:type(u(p))(1,1,1000)\nsys.argv=sys.argv[1:];exec(open(sys.argv[0]).read())"
fresh(); install(V1); one = snap(H); p = subprocess.run([sys.executable, "-c", code, F, "install", V2, H, S], capture_output=True, text=True)
ok("full disk: refused, nothing changed", p.returncode == 1 and "too full" in p.stderr and snap(H) == one, p.stderr)

# check: what is wrong
def says(name, word): p = run("check", H, S); ok(f"check: {name}", (word in p.stdout) if word else p.stdout == "", p.stdout + p.stderr)
says("nothing", ""); bad_list("{"); says("damaged list", "list of files is damaged"); fresh(); install(V1); install(V2, stop=6); says("half an update", "stopped half way")
write(H, {".config/nexusos/config.json": '{"a"'}); says("damaged settings", "settings are damaged")

# a file without which there is no desktop comes back; another one that you deleted does not
N = tree({".config/quickshell/nexus/shell.qml": "s", ".config/b.conf": "b", ".local/bin/tool": "t"})
b = fresh(); install(N)
for f in ("quickshell/nexus/shell.qml", "b.conf"): os.remove(f"{H}/.config/{f}")
p = install(N); ok("a needed file that is missing comes back, one you deleted does not", p.returncode == 0 and os.path.exists(H + "/.config/quickshell/nexus/shell.qml") and not os.path.exists(H + "/.config/b.conf"), p.stdout + p.stderr)
# ... and the way back stays
def nx(n): return tree({".config/quickshell/nexus/shell.qml": "s" + n, ".config/v": n})
def got(f): return open(f"{H}/.config/{f}").read() if os.path.exists(f"{H}/.config/{f}") else None
N1, N2 = nx("1"), nx("2"); Q = "quickshell/nexus/shell.qml"
fresh(); install(N1); install(N2); os.remove(f"{H}/.config/{Q}"); install(N2); p = run("back", H, S); ok("a needed file put back, then back: the version before", (got(Q), got("v")) == ("s1", "1"), p.stdout + p.stderr + str(got(Q)))
fresh(); install(N1); os.remove(f"{H}/.config/{Q}"); install(N2); p = run("back", H, S); ok("a needed file was missing before the update, then back: it is not taken away", (got(Q), got("v")) == ("s2", "1"), p.stdout + p.stderr)
# the same text, but a program only since the new version; a program that you switched off stays off
runs = lambda: bool(os.stat(H + "/.local/bin/tool").st_mode & 0o100)
b = fresh(); install(N); os.chmod(N + "/.local/bin/tool", 0o755); p = install(N); ok("a file that became a program can be started", runs(), p.stdout + p.stderr)
os.chmod(H + "/.local/bin/tool", 0o644); p = install(N); ok("a program that you switched off stays off", not runs(), p.stdout + p.stderr)
uninstall_gives(b, "... and uninstall: as before")

b = fresh(); os.rename(H + "/.config", H + "/dots"); os.symlink("dots", H + "/.config"); b = snap(H)
p = install(V1); ok("a linked folder is refused, nothing changed", p.returncode == 1 and snap(H) == b, p.stderr)

# a "back" that was refused does not stay the version to go back to
fresh(); install(N1); install(N2); os.rename(H + "/.config/quickshell", H + "/q"); os.symlink("../q", H + "/.config/quickshell"); p = run("back", H, S)
os.remove(H + "/.config/quickshell"); os.rename(H + "/q", H + "/.config/quickshell"); install(nx("3")); q = run("back", H, S)
ok("back refused, then an update, then back: the version before that update", p.returncode == 1 and (got(Q), got("v")) == ("s2", "2"), p.stderr + q.stderr + str(got("v")))
# stopped while an old version is deleted: what is left of it is not taken for a whole one
code = "import os,shutil,sys;f=shutil.rmtree\ndef g(p,*a,**k):\n if 'previous' in str(p) and '.new' not in str(p) and os.path.exists(p+'/.config/v'): os.remove(p+'/.config/v'); os._exit(9)\n f(p,*a,**k)\nshutil.rmtree=g;sys.argv=sys.argv[1:];exec(open(sys.argv[0]).read())"
fresh(); install(N1); install(N2); p = subprocess.run([sys.executable, "-c", code, F, "install", nx("3"), H, S]); run("back", H, S); ok("stopped while the version before the last is deleted, then back: no file is lost", p.returncode == 9 and got("v") is not None and got(Q) is not None, str((p.returncode, got("v"), got(Q))))
# a folder that you linked to somewhere else after the install: nothing in there is deleted
b = fresh(); install(V1); os.rename(H + "/icons", H + "/dots"); os.symlink("dots", H + "/icons"); p = run("uninstall", H, S); ok("uninstall does not reach through a link", p.returncode == 0 and os.path.exists(H + "/dots/small/i.svg") and not os.path.exists(H + "/flip/f"), p.stdout + p.stderr)
b = fresh(); install(V1); os.rename(H + "/.config", H + "/dots"); os.symlink("dots", H + "/.config"); os.remove(H + "/dots/a.conf"); p = run("uninstall", H, S); d = [x for x in os.listdir(H) if x.startswith("nexusos-removed")]
ok("... and does not write through it: the file you had before is put aside", p.returncode == 0 and not os.path.exists(H + "/dots/a.conf") and len(d) == 1 and open(f"{H}/{d[0]}/.config/a.conf").read() == "mine", p.stdout + p.stderr)
# uninstall that was stopped, run again: your old files are not taken for changes of yours
b = fresh(); install(V1); p = run("uninstall", H, S, stop=2); uninstall_gives(b, "uninstall stopped, run again: as before"); ok("... and nothing of yours is called changed", p.returncode == 9 and not any(d.startswith("nexusos-removed") for d in os.listdir(H)), str(os.listdir(H)))
# files that a power cut left empty are written again
fresh(); install(V1, stop=8); empty = [f for f in (".config/b.conf", ".config/old/gone.conf", ".config/old/edited.conf", "flip/f", "icons/small/i.svg") if os.path.exists(f"{H}/{f}")]
for f in empty: open(f"{H}/{f}", "w").close()
p = install(V1); ok("files that a power cut left empty are written again", empty and all(open(f"{H}/{f}").read() for f in empty), str(empty) + p.stdout + p.stderr)
# a folder that belongs to someone else: said before anything is written
if os.getuid():
    fresh(); os.makedirs(H + "/icons/small"); os.chmod(H + "/icons/small", 0o555); one = snap(H); p = install(V1, "--dry-run"); q = install(V1); now = snap(H); os.chmod(H + "/icons/small", 0o755)
    ok("a folder you may not write in: refused, nothing changed", p.returncode == q.returncode == 1 and "may not write" in q.stderr and now == one, p.stderr + q.stderr)
# many small files take whole blocks
code = "import shutil,sys;u=shutil.disk_usage\nshutil.disk_usage=lambda p:type(u(p))(1,1,18 << 20)\nsys.argv=sys.argv[1:];exec(open(sys.argv[0]).read())"
fresh(); p = subprocess.run([sys.executable, "-c", code, F, "install", tree({f"many/{n}": "x" for n in range(1500)}), H, S, "--dry-run"], capture_output=True, text=True); ok("full disk: small files count as whole blocks", p.returncode == 1 and "too full" in p.stderr, p.stdout + p.stderr)
shutil.rmtree(W); sys.exit(bad)
