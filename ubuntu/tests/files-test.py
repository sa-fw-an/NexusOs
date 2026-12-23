#!/usr/bin/env python3
"""tests/files-test.py: lib/files.py on small made-up trees in a temporary folder (needs nothing, takes a second).
Install, update, stop in the middle, uninstall: a home folder with your own files must come back exactly."""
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

b = fresh(); os.rename(H + "/.config", H + "/dots"); os.symlink("dots", H + "/.config"); b = snap(H)
p = install(V1); ok("a linked folder is refused, nothing changed", p.returncode == 1 and snap(H) == b, p.stderr)
shutil.rmtree(W); sys.exit(bad)
