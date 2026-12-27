#!/usr/bin/env python3
"""Copy a prepared NexusOS tree into a home folder, with a backup, and take it out again. The same for every distribution.

  files.py install TREE HOME STATE [--dry-run]     files.py uninstall HOME STATE [--dry-run]

STATE/manifest.json lists every file written with its hash; STATE/backup/ holds what was there before the FIRST install
(a second install never touches it). Installing again keeps files you changed: the new version goes to STATE/new/.
Files that a new version of the tree no longer has are taken out, unless you changed them.
@HOME@ in a file stands for the home folder, for formats that cannot say $HOME."""
import hashlib, json, os, shutil, sys, time

dry = "--dry-run" in sys.argv
args = [a for a in sys.argv[1:] if a != "--dry-run"]

def digest(p):
    if os.path.islink(p): return "link:" + os.readlink(p)
    if not os.path.isfile(p): return "not a file"
    with open(p, "rb") as h: return hashlib.sha256(h.read()).hexdigest()
def filled(src, home):
    """The contents of src for this home folder if it has @HOME@ in it, otherwise None: copy it as it is."""
    if os.path.islink(src): return None
    with open(src, "rb") as h: data = h.read()
    return data.replace(b"@HOME@", os.fsencode(home)) if b"@HOME@" in data else None
def put(src, dst, data=None):
    """Replace dst with src (or data, with src's mode), never writing through a link."""
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    tmp = dst + ".nexusos-tmp"
    if os.path.lexists(tmp): os.remove(tmp)
    if data is None: shutil.copy2(src, tmp, follow_symlinks=False)
    else:
        with open(tmp, "wb") as h: h.write(data)
        shutil.copystat(src, tmp)
    os.replace(tmp, dst)
def walk(root):
    for d, dirs, files in os.walk(root):
        for f in sorted(files) + [x for x in dirs if os.path.islink(os.path.join(d, x))]:
            yield os.path.relpath(os.path.join(d, f), root)
def load(state):
    try:
        with open(os.path.join(state, "manifest.json")) as h: return json.load(h)
    except FileNotFoundError: return {"files": {}, "backup": [], "dirs": []}
def save(state, m):
    tmp = os.path.join(state, "manifest.json.tmp")
    with open(tmp, "w") as h: json.dump(m, h, indent=0, sort_keys=True)
    os.replace(tmp, os.path.join(state, "manifest.json"))

def install(tree, home, state):
    m = load(state); rels = list(walk(tree))
    # a linked folder usually belongs to a dotfiles repository: writing through it would change that repository
    dirs = sorted({d for r in rels for d in parents(r)})
    # an install that was stopped: what it was going to write, so that those files are not taken for changes of yours
    pending = m.get("pending") or {}; here = set(rels); swapped = set()
    def ours(r): return r in m["files"] and digest(os.path.join(home, r)) in (m["files"][r], pending.get(r))
    for d in dirs:      # swapped: a file or link of the last version that is a folder in this one, or the other way round
        p = os.path.join(home, d)
        if os.path.lexists(p) and (os.path.islink(p) or not os.path.isdir(p)):
            if d not in here and ours(d): swapped.add(d)
            elif os.path.islink(p): sys.exit(f"~/{d} is a symbolic link (a dotfiles repository?). Move it away first; nothing was changed.")
            else: sys.exit(f"~/{d} exists and is not a folder; nothing was changed.")
    for r in rels:
        p = os.path.join(home, r)
        if os.path.isdir(p) and not os.path.islink(p):
            if r in m["dirs"] and all((f := os.path.join(r, x)) not in here and ours(f) for x in walk(p)): swapped.add(r)
            else: sys.exit(f"~/{r} is a folder where NexusOS has a file; nothing was changed.")
    n = dict(new=0, updated=0, backed_up=0, same=0, yours=0, gone=0); kept = []; plan = []
    for r in rels:
        src, dst = os.path.join(tree, r), os.path.join(home, r)
        data = filled(src, home)
        h = hashlib.sha256(data).hexdigest() if data is not None else digest(src)
        exists = os.path.lexists(dst) and r not in swapped and not swapped.intersection(parents(r)); cur = digest(dst) if exists else None
        if r in m["files"]:
            if cur == h: n["same"] += 1; m["files"][r] = h; continue
            if cur not in (m["files"][r], pending.get(r)) and not (r in pending and not exists):   # changed or deleted by you
                if h == m["files"][r]: n["yours"] += 1      # and there is no newer version of it
                else: kept.append(r); plan.append(("keep", r, src, dst, data, h))
                continue
            n["updated"] += 1; plan.append(("write", r, src, dst, data, h))
        elif exists: n["backed_up"] += 1; plan.append(("backup", r, src, dst, data, h))
        else: n["new"] += 1; plan.append(("write", r, src, dst, data, h))
    drop = []
    for r in [r for r in m["files"] if r not in here]:      # not in this version any more
        exists = os.path.lexists(os.path.join(home, r))
        if exists and not ours(r): n["yours"] += 1
        elif exists or r not in m["backup"]: n["gone"] += exists; drop.append(r)
    if not dry:
        os.makedirs(state, exist_ok=True)
        shutil.rmtree(os.path.join(state, "new"), ignore_errors=True)       # of the last update
        for d in dirs:
            if (d in swapped or not os.path.isdir(os.path.join(home, d))) and d not in m["dirs"]: m["dirs"].append(d)
        # 1. back everything up and write the plan down, 2. only then change files (safe to interrupt and run again)
        for kind, r, src, dst, data, h in plan:
            if kind == "backup":
                put(dst, os.path.join(state, "backup", r)); m["backup"].append(r); m["files"][r] = digest(dst)
            elif kind == "write" and r not in m["files"]: m["files"][r] = h
        m["pending"] = {r: h for kind, r, _, _, _, h in plan if kind in ("write", "backup")}; save(state, m)
        for r in drop:
            dst = os.path.join(home, r)
            if os.path.lexists(dst): os.remove(dst)
            if r in m["backup"] and r not in swapped: put(os.path.join(state, "backup", r), dst); m["backup"].remove(r)
            if r not in m["backup"]: del m["files"][r]
        for d in sorted(set(m["dirs"]) - set(dirs), key=len, reverse=True):     # folders this installer made and that are empty now
            try: os.rmdir(os.path.join(home, d))
            except FileNotFoundError: pass
            except OSError: continue        # something of yours is in it: uninstall tries again
            m["dirs"].remove(d)
        for kind, r, src, dst, data, h in plan:
            if kind == "keep": put(src, os.path.join(state, "new", r), data)
            else: put(src, dst, data); m["files"][r] = h
        m["pending"] = {}; save(state, m)
    print(f"files: {n['new']} new, {n['updated']} updated, {n['same'] + n['yours']} left as they are, {n['gone']} no longer needed, {n['backed_up']} of yours backed up and replaced")
    if kept:
        print(f"files: {len(kept)} kept as you changed them (new versions in {state}/new):")
        for r in kept[:15]: print("  ~/" + r)
        if len(kept) > 15: print(f"  and {len(kept) - 15} more")

def parents(r):
    d = os.path.dirname(r)
    while d: yield d; d = os.path.dirname(d)

def uninstall(home, state):
    m = load(state); pending = m.get("pending") or {}
    old = set(m["backup"]); saved = os.environ.get("NEXUS_SAVED") or os.path.join(home, "nexusos-removed-" + time.strftime("%Y%m%d-%H%M%S")); ch = rest = gone = 0
    for r, h in m["files"].items():
        dst = os.path.join(home, r); there = os.path.lexists(dst)
        if there and digest(dst) == "not a file":
            print(f"  ~/{r} is not the file that was installed: left alone" + (f"; the one you had before is in {saved}" if r in old else ""))
            if r in old and not dry: put(os.path.join(state, "backup", r), os.path.join(saved, r))
            continue
        if there and digest(dst) not in (h, pending.get(r)):
            ch += 1
            if not dry: s = os.path.join(saved, r); os.makedirs(os.path.dirname(s), exist_ok=True); shutil.copy2(dst, s, follow_symlinks=False)
        if not dry and os.path.lexists(dst + ".nexusos-tmp"): os.remove(dst + ".nexusos-tmp")      # of an install that was stopped
        if r in old:
            rest += 1
            if not dry: put(os.path.join(state, "backup", r), dst)
        elif there:
            gone += 1
            if not dry: os.remove(dst)
    if not dry:
        dirs = {os.path.join(home, d) for d in m["dirs"]}   # and those the installer script made (one full path per line)
        if os.path.exists(os.path.join(state, "dirs")):
            with open(os.path.join(state, "dirs")) as f: dirs |= {d for d in f.read().splitlines() if d.startswith(home + "/")}
        shutil.rmtree(state, ignore_errors=True)
        for d in sorted(dirs, key=len, reverse=True):
            try: os.rmdir(d)
            except OSError: pass  # not empty: something of yours, or already gone
    print(f"files: {rest} of yours restored, {gone} removed" + (f"; {ch} changed since the install, copies in {saved}" if ch else ""))

if args[0] == "install": install(*map(os.path.abspath, args[1:4]))
elif args[0] == "uninstall": uninstall(*map(os.path.abspath, args[1:3]))
