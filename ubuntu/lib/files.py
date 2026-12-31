#!/usr/bin/env python3
"""Copy a prepared NexusOS tree into a home folder, with a backup, and take it out again. The same for every distribution.

  files.py install TREE HOME STATE [--dry-run]     files.py uninstall HOME STATE [--dry-run]
  files.py back HOME STATE [--dry-run]             files.py check HOME STATE

STATE/manifest.json lists every file written with its hash; STATE/backup/ holds what was there before the FIRST install
(a second install never touches it). Installing again keeps files you changed: the new version goes to STATE/new/.
Files that a new version of the tree no longer has are taken out, unless you changed them.
STATE/previous/ holds the files of the version before, as they were written; "back" installs them again. An update that was stopped
leaves it alone, so "back" also undoes half an update.
"check" prints one line for each thing that is wrong with the notes of the installer or the settings.
@HOME@ in a file stands for the home folder, for formats that cannot say $HOME."""
import hashlib, json, os, shutil, sys, time

TMP = ".nexusos-tmp"
EMPTY = hashlib.sha256(b"").hexdigest()
# without these there is no desktop, and "doctor" says to install again: they come back when they are missing. Other files you deleted stay away
NEEDED = {".config/hypr/hyprland.lua", ".config/quickshell/nexus/shell.qml", ".config/nexusos/config.json", ".local/bin/nexus-pkg"}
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
    tmp = dst + TMP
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
def runs(p): return not os.path.islink(p) and bool(os.stat(p).st_mode & 0o100)
def waiting(m): return {r: (h if isinstance(h, list) else [h]) + [EMPTY] for r, h in (m.get("pending") or {}).items()}     # what may be on the disk since an install that was stopped; a power cut leaves empty files
def linked(home, r): return any(os.path.islink(os.path.join(home, d)) for d in parents(r))      # you moved the folder somewhere else: what is in it is yours now
def notes(p):
    try:
        with open(p) as h: m = json.load(h)
        return m if isinstance(m, dict) and isinstance(m.get("files"), dict) and isinstance(m.get("backup"), list) and isinstance(m.get("dirs"), list) else None
    except (OSError, ValueError): return None
def load(state):
    """The manifest; damaged (a power cut, a full disk): the one before it, whose "pending" covers what was written since.
    None = both are lost, though files were installed."""
    p = os.path.join(state, "manifest.json")
    m = notes(p) or notes(p + ".old")
    if m is None and not any(map(os.path.lexists, (p, p + ".old", os.path.join(state, "backup")))): return {"files": {}, "backup": [], "dirs": []}
    return m
def save(state, m):
    p = os.path.join(state, "manifest.json"); tmp = p + ".tmp"
    with open(tmp, "w") as h: json.dump(m, h, indent=0, sort_keys=True); h.flush(); os.fsync(h.fileno())
    if notes(p):        # there is always a whole one on the disk
        with open(p, "rb") as h, open(p + ".old.tmp", "wb") as o: o.write(h.read()); o.flush(); os.fsync(o.fileno())
        os.replace(p + ".old.tmp", p + ".old")
    os.replace(tmp, p)
def rebuilt(tree, home, state):
    """Both manifests are lost: what is certain about the files of this version. The rest is taken for yours, so it is backed up or kept."""
    m = {"files": {}, "backup": [], "dirs": []}; there = os.path.lexists(os.path.join(state, "manifest.json"))
    for r in walk(tree):
        src, dst, old = os.path.join(tree, r), os.path.join(home, r), os.path.join(state, "backup", r)
        if not os.path.lexists(dst): continue
        cur, data = digest(dst), filled(src, home); b = os.path.lexists(old)
        if b and cur == digest(old): continue       # not replaced yet
        if (b or there) and cur == (hashlib.sha256(data).hexdigest() if data is not None else digest(src)): m["files"][r] = cur
        elif b: m["files"][r] = ""      # ours or changed by you: the new version goes to STATE/new
        else: continue
        if b: m["backup"].append(r)
    return m
def keep_previous(home, state, m):
    """The files of the version that is installed now, without those you changed. Whole or not at all."""
    p = os.path.join(state, "previous"); new = p + ".new"; shutil.rmtree(new, ignore_errors=True); os.makedirs(new)
    for r, h in m["files"].items():
        if digest(os.path.join(home, r)) == h:
            os.makedirs(os.path.dirname(os.path.join(new, r)), exist_ok=True)
            shutil.copy2(os.path.join(home, r), os.path.join(new, r), follow_symlinks=False)
    away(p); os.replace(new, p)
def away(p):
    """Delete a folder: renamed first, so that a half deleted one is never taken for a whole version."""
    old = p + ".old"; shutil.rmtree(old, ignore_errors=True)
    if os.path.lexists(p): os.replace(p, old); shutil.rmtree(old, ignore_errors=True)

def install(tree, home, state, going_back=False):
    m = load(state); rels = list(walk(tree))
    if m is None: m = rebuilt(tree, home, state); print("files: the installer's list of files was damaged; it is made again from what is there")
    # a linked folder usually belongs to a dotfiles repository: writing through it would change that repository
    dirs = sorted({d for r in rels for d in parents(r)})
    # an install that was stopped: what it was going to write, so that those files are not taken for changes of yours
    pending = waiting(m); here = set(rels); swapped = set()
    def ours(r): return r in m["files"] and not linked(home, r) and digest(os.path.join(home, r)) in (m["files"][r], *pending.get(r, ()))
    def rest(r): return r.endswith(TMP) and r[:-len(TMP)] in pending      # half written when it was stopped
    for d in dirs:      # swapped: a file or link of the last version that is a folder in this one, or the other way round
        p = os.path.join(home, d)
        if os.path.lexists(p) and (os.path.islink(p) or not os.path.isdir(p)):
            if d not in here and ours(d): swapped.add(d)
            elif os.path.islink(p): sys.exit(f"~/{d} is a symbolic link (a dotfiles repository?). Move it away first; nothing was changed.")
            else: sys.exit(f"~/{d} exists and is not a folder; nothing was changed.")
    for r in rels:
        p = os.path.join(home, r)
        if os.path.isdir(p) and not os.path.islink(p):
            if r in m["dirs"] and all((f := os.path.join(r, x)) not in here and (ours(f) or rest(f)) for x in walk(p)): swapped.add(r)
            else: sys.exit(f"~/{r} is a folder where NexusOS has a file; nothing was changed.")
    n = dict(new=0, updated=0, backed_up=0, same=0, yours=0, gone=0); kept = []; plan = []; made_to_run = []; again = set()
    for r in rels:
        src, dst = os.path.join(tree, r), os.path.join(home, r)
        data = filled(src, home)
        h = hashlib.sha256(data).hexdigest() if data is not None else digest(src)
        exists = os.path.lexists(dst) and r not in swapped and not swapped.intersection(parents(r)); cur = digest(dst) if exists else None
        if r in m["files"]:
            if cur == h:
                n["same"] += 1; m["files"][r] = h
                if runs(src) and not runs(dst) and r not in m.get("programs", ()): made_to_run.append(dst)     # a program only since this version
                continue
            if cur not in (m["files"][r], *pending.get(r, ())) and not ((r in pending or r in NEEDED) and not exists):   # changed or deleted by you
                if h == m["files"][r]: n["yours"] += 1      # and there is no newer version of it
                else: kept.append(r); plan.append(("keep", r, src, dst, data, h))
                continue
            if r in NEEDED and not exists and h == m["files"][r]: again.add(r)      # only put back: no new version
            n["updated"] += 1; plan.append(("write", r, src, dst, data, h))
        elif exists: n["backed_up"] += 1; plan.append(("backup", r, src, dst, data, h))
        else: n["new"] += 1; plan.append(("write", r, src, dst, data, h))
    drop = []
    for r in [r for r in m["files"] if r not in here]:      # not in this version any more
        exists = os.path.lexists(os.path.join(home, r))
        if going_back and r in NEEDED: continue       # it was missing when that version was kept: the newer one stays
        if exists and not ours(r): n["yours"] += 1
        elif exists or r not in m["backup"]: n["gone"] += exists; drop.append(r)
    for p in sorted({os.path.dirname(dst) for k, _, _, dst, _, _ in plan if k != "keep"} | {os.path.dirname(os.path.join(home, r)) for r in drop if os.path.lexists(os.path.join(home, r))}):
        while not os.path.lexists(p): p = os.path.dirname(p)
        if os.path.isdir(p) and not os.access(p, os.W_OK | os.X_OK): sys.exit(f"You may not write in {p} (made by a program that ran as root?). Make it yours first: sudo chown -R \"$USER\" '{p}'. Nothing was changed.")
    def size(p):        # what it takes on the disk: whole blocks, and most of the files are small
        if not os.path.lexists(p): return 0
        return os.lstat(p).st_size if os.path.islink(p) else -(-os.lstat(p).st_size // 4096) * 4096
    update = bool(m["files"]) and not pending and (bool(drop) or any(k != "keep" and r not in again for k, r, *_ in plan))
    need = sum(size(src) + (size(dst) if k == "backup" else 0) for k, r, src, dst, _, _ in plan) + (sum(size(os.path.join(home, r)) for r in m["files"]) if update else 0)
    room = home
    while not os.path.exists(room): room = os.path.dirname(room)
    free = shutil.disk_usage(room).free
    if need + (1 << 24) > free: sys.exit(f"The disk is too full: {need // 1000000 + 17} MB are needed in {home}, {free // 1000000} MB are free. Nothing was changed.")
    if not dry:
        os.makedirs(state, exist_ok=True)
        going = os.path.join(state, "going-back")
        if not going_back and os.path.isdir(going): away(os.path.join(state, "previous")); os.replace(going, os.path.join(state, "previous"))      # a "back" that was refused or stopped: that version is still the one to go back to
        for r in pending:
            if os.path.lexists(os.path.join(home, r + TMP)): os.remove(os.path.join(home, r + TMP))
        if update: keep_previous(home, state, m)
        shutil.rmtree(os.path.join(state, "new"), ignore_errors=True)       # of the last update
        for d in dirs:
            if (d in swapped or not os.path.isdir(os.path.join(home, d))) and d not in m["dirs"]: m["dirs"].append(d)
        # 1. back everything up and write the plan down, 2. only then change files (safe to interrupt and run again)
        for kind, r, src, dst, data, h in plan:
            if kind == "backup":
                put(dst, os.path.join(state, "backup", r)); m["backup"].append(r); m["files"][r] = digest(dst)
            elif kind == "write" and r not in m["files"]: m["files"][r] = h
        for kind, r, _, _, _, h in plan:
            if kind != "keep": pending.setdefault(r, []).append(h)
        for r in drop: pending.setdefault(r, [])        # missing from now on, and not because of you
        if plan or drop: os.sync()      # the backup is on the disk before anything of yours is replaced
        m["pending"] = pending; save(state, m)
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
        for p in made_to_run: os.chmod(p, os.stat(p).st_mode | 0o111)
        m["programs"] = [r for r in rels if runs(os.path.join(tree, r))]
        if plan or drop: os.sync()
        m["pending"] = {}; save(state, m)
    print(f"files: {n['new']} new, {n['updated']} updated, {n['same'] + n['yours']} left as they are, {n['gone']} no longer needed, {n['backed_up']} of yours backed up and replaced")
    if kept:
        print(f"files: {len(kept)} kept as you changed them (new versions in {state}/new):")
        for r in kept[:15]: print("  ~/" + r)
        if len(kept) > 15: print(f"  and {len(kept) - 15} more")

def parents(r):
    d = os.path.dirname(r)
    while d: yield d; d = os.path.dirname(d)

def back(home, state):
    prev, going = os.path.join(state, "previous"), os.path.join(state, "going-back")
    if not os.path.isdir(going):    # still there: this was stopped before
        if not os.path.isdir(prev): sys.exit("There is no version to go back to: it is kept from the next update on. Nothing was changed.")
        if dry: return install(prev, home, state, True)
        os.replace(prev, going)
    install(going, home, state, True)     # keeps the version you leave as "previous"
    if not dry: away(going)

def check(home, state):
    p = os.path.join(state, "manifest.json"); m = notes(p)
    if m is None and any(map(os.path.lexists, (p, p + ".old", os.path.join(state, "backup")))): print("the installer's list of files is damaged; running the installer again repairs it")
    elif m is None and os.path.isdir(state): print("the installation was stopped before any file was copied: run the installer again")
    if m and m.get("pending"): print("an update was stopped half way: run the installer again, or go back with: install.sh back")
    c = os.path.join(home, ".config/nexusos/config.json")
    try:
        with open(c, "rb") as h:
            if not isinstance(json.loads(h.read()), dict): raise ValueError
    except FileNotFoundError: pass
    except OSError as e: print(f"the settings can't be read: {c}: {e.strerror}")
    except ValueError: print(f"the settings are damaged ({c}): the shell puts the last good copy back when it starts")
    for d in (home, os.path.join(home, ".config"), os.path.join(home, ".local/state")):
        if os.path.isdir(d) and not os.access(d, os.W_OK): print(f"nothing can be saved in {d}: you may not write there")
    free = shutil.disk_usage(home).free
    if free < 200000000: print(f"the disk is almost full: {free // 1000000} MB are free in {home}")

def uninstall(home, state):
    m = load(state)
    b = os.path.join(state, "backup")
    if m is None and not any(os.path.lexists(os.path.join(state, x)) for x in ("manifest.json", "manifest.json.old")) \
            and all(r.endswith(TMP) or digest(os.path.join(b, r)) == digest(os.path.join(home, r)) for r in walk(b)):
        m = {"files": {}, "backup": [], "dirs": []}     # a first install that was stopped before it changed anything
    if m is None: sys.exit("The installer's list of files is damaged. Run the installer once more, which makes it again, then uninstall. Nothing was changed.")
    pending = waiting(m)
    old = set(m["backup"]); saved = os.environ.get("NEXUS_SAVED") or os.path.join(home, "nexusos-removed-" + time.strftime("%Y%m%d-%H%M%S")); ch = rest = gone = 0
    for r, h in m["files"].items():
        dst = os.path.join(home, r); there = os.path.lexists(dst)
        away_from_here = linked(home, r)
        if there and digest(dst) == "not a file" or away_from_here and (there or r in old):
            print(f"  ~/{r} is {'in a folder that is a link now' if away_from_here else 'not the file that was installed'}: left alone" + (f"; the one you had before is in {saved}" if r in old else ""))
            if r in old and not dry: put(os.path.join(state, "backup", r), os.path.join(saved, r))
            continue
        if not dry and os.path.lexists(dst + TMP): os.remove(dst + TMP)      # of an install that was stopped
        if r in old and there and digest(dst) == digest(os.path.join(b, r)): rest += 1; continue        # put back already, before this was stopped
        if there and digest(dst) not in (h, *pending.get(r, ())):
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
        away(state)
        for d in sorted(dirs, key=len, reverse=True):
            try: os.rmdir(d)
            except OSError: pass  # not empty: something of yours, or already gone
    print(f"files: {rest} of yours restored, {gone} removed" + (f"; {ch} changed since the install, copies in {saved}" if ch else ""))

COMMANDS = {"install": (install, 3), "uninstall": (uninstall, 2), "back": (back, 2), "check": (check, 2)}
if len(args) < 1 or args[0] not in COMMANDS or len(args) <= COMMANDS[args[0]][1]: sys.exit(__doc__)
try: COMMANDS[args[0]][0](*map(os.path.abspath, args[1:COMMANDS[args[0]][1] + 1]))
except OSError as e: sys.exit(f"{e.strerror}: {e.filename or "the home folder"}. Run this again when that is solved: it goes on where it stopped.")
