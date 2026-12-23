#!/usr/bin/env python3
"""Copy the NexusOS tree into a home folder, with a backup, and take it out again.

  files.py install TREE HOME STATE [--dry-run]     files.py uninstall HOME STATE [--dry-run]

STATE/manifest.json lists every file written with its hash; STATE/backup/ holds what was there before the FIRST install
(a second install never touches it). Installing again keeps files you changed: the new version goes to STATE/new/."""
import hashlib, json, os, shutil, sys, time

dry = "--dry-run" in sys.argv
args = [a for a in sys.argv[1:] if a != "--dry-run"]
PLACEHOLDER = (".config/nexusos/config.json", ".config/qt6ct/qt6ct.conf", ".local/share/applications/nexus-disk-image-mounter.desktop",
               ".local/share/applications/localsend.desktop")

def digest(p):
    if os.path.islink(p): return "link:" + os.readlink(p)
    with open(p, "rb") as h: return hashlib.sha256(h.read()).hexdigest()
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
    for d in dirs:
        if os.path.islink(os.path.join(home, d)):
            sys.exit(f"~/{d} is a symbolic link (a dotfiles repository?). Move it away first; nothing was changed.")
        if os.path.lexists(os.path.join(home, d)) and not os.path.isdir(os.path.join(home, d)):
            sys.exit(f"~/{d} exists and is not a folder; nothing was changed.")
    for r in rels:
        if os.path.isdir(os.path.join(home, r)) and not os.path.islink(os.path.join(home, r)):
            sys.exit(f"~/{r} is a folder where NexusOS has a file; nothing was changed.")
    n = dict(new=0, updated=0, backed_up=0, same=0); kept = []; plan = []
    for r in rels:
        src, dst, data = os.path.join(tree, r), os.path.join(home, r), None
        if r in PLACEHOLDER:
            with open(src, "rb") as h: data = h.read().replace(b"@HOME@", os.fsencode(home))
        h = hashlib.sha256(data).hexdigest() if data is not None else digest(src)
        exists = os.path.lexists(dst); cur = digest(dst) if exists else None
        if r in m["files"]:
            if cur == h: n["same"] += 1; m["files"][r] = h; continue
            if cur != m["files"][r] and not (m.get("pending") and not exists): kept.append(r); plan.append(("keep", r, src, dst, data, h)); continue  # changed or deleted by you
            n["updated"] += 1; plan.append(("write", r, src, dst, data, h))
        elif exists: n["backed_up"] += 1; plan.append(("backup", r, src, dst, data, h))
        else: n["new"] += 1; plan.append(("write", r, src, dst, data, h))
    if not dry:
        os.makedirs(state, exist_ok=True)
        for d in dirs:
            if not os.path.isdir(os.path.join(home, d)) and d not in m["dirs"]: m["dirs"].append(d)
        # 1. back everything up and write the plan down, 2. only then change files (safe to interrupt and run again)
        for kind, r, src, dst, data, h in plan:
            if kind == "backup":
                b = os.path.join(state, "backup", r); os.makedirs(os.path.dirname(b), exist_ok=True)
                shutil.copy2(dst, b, follow_symlinks=False); m["backup"].append(r); m["files"][r] = digest(dst)
            elif kind == "write" and r not in m["files"]: m["files"][r] = h
        m["pending"] = True; save(state, m)
        for kind, r, src, dst, data, h in plan:
            if kind == "keep": put(src, os.path.join(state, "new", r), data)
            else: put(src, dst, data); m["files"][r] = h
        m["pending"] = False; save(state, m)
    print(f"files: {n['new']} new, {n['updated']} updated, {n['same']} unchanged, {n['backed_up']} of yours backed up and replaced")
    if kept:
        print(f"files: {len(kept)} kept as you changed them (new versions in {state}/new):")
        for r in kept[:15]: print("  ~/" + r)
        if len(kept) > 15: print(f"  and {len(kept) - 15} more")

def parents(r):
    d = os.path.dirname(r)
    while d: yield d; d = os.path.dirname(d)

def uninstall(home, state):
    m = load(state)
    if not m["files"]: sys.exit("nothing to uninstall (no manifest in " + state + ")")
    old = set(m["backup"]); saved = os.environ.get("NEXUS_SAVED") or os.path.join(home, "nexusos-removed-" + time.strftime("%Y%m%d-%H%M%S")); ch = rest = gone = 0
    for r, h in m["files"].items():
        dst = os.path.join(home, r); there = os.path.lexists(dst)
        if there and digest(dst) != h:
            ch += 1
            if not dry: s = os.path.join(saved, r); os.makedirs(os.path.dirname(s), exist_ok=True); shutil.copy2(dst, s, follow_symlinks=False)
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
        shutil.rmtree(state)
        for d in sorted(dirs, key=len, reverse=True):
            try: os.rmdir(d)
            except OSError: pass  # not empty: something of yours, or already gone
    print(f"files: {rest} of yours restored, {gone} removed" + (f"; {ch} changed since the install, copies in {saved}" if ch else ""))

if args[0] == "install": install(*map(os.path.abspath, args[1:4]))
elif args[0] == "uninstall": uninstall(*map(os.path.abspath, args[1:3]))
