#!/usr/bin/env python3
"""The list of files Spotlight searches: filelist.py OUT LIMIT SECONDS FOLDER...

One line per entry: type (d or f), depth, path. With more entries than LIMIT every folder gets a fair share: small folders
are listed whole, only the biggest ones lose their deepest entries, and the user's own folders (Documents, Pictures, ...)
count four times. A list that is not complete starts with "# <entries seen>", and "+" when the time ran out as well.
Folders are read level by level, taking turns between the folders of the home folder, so running out of time also costs
only the deepest entries of the biggest folders. Hidden and generated files are left out.
"""
import glob
import os
import sys
import time
from collections import deque

SKIP = {b"node_modules", b"__pycache__", b"target", b"build", b"cmake", b"CMakeFiles", b"obj", b"pkg"}
MOST = 2_000_000  # entries looked at, at most
PORTION = 2000  # entries of one folder read in one turn


class Folder:
    __slots__ = ("path", "depth", "dirs", "files", "count", "entries", "size", "weight")

    def __init__(self, path, depth, weight=1):
        self.path, self.depth, self.weight = path, depth, weight
        self.dirs, self.files, self.count, self.entries, self.size = (), (), 0, None, 0


def own_folders(home):
    """Documents, Pictures, ... in the user's language."""
    found = {os.path.join(home, n) for n in (b"Documents", b"Downloads", b"Desktop", b"Pictures", b"Videos", b"Music")}
    try:
        with open(os.path.join(home, b".config/user-dirs.dirs"), "rb") as f:
            for line in f:
                if line.startswith(b"XDG_") and b"=" in line:
                    found.add(line.split(b"=", 1)[1].strip().strip(b'"').replace(b"$HOME", home).rstrip(b"/"))
    except OSError:
        pass
    found.discard(home)
    return found


def skipped(name):
    return name[:1] == b"." or b"\n" in name or b"\t" in name


def is_folder(e):
    """A link that points to itself or into a closed folder is only a name; it must not end the reading of its folder."""
    try:
        return e.is_dir()
    except OSError:
        return False


def generated(name, folder):
    """What compilers and package managers make. A document may be called "build-plan.pdf" or "target"."""
    return name in SKIP or name.startswith(b"build-") if folder else name.endswith((b".o", b".so"))


def read(roots, home, limit, end):
    """Reads the folders; returns the roots, every folder in reading order, the number of entries and whether time ran out."""
    own, once, order, total, ref = own_folders(home), set(roots), [], 0, os.path.join(home, b"src/ref")
    real = [os.path.join(os.path.realpath(r), b"") for r in roots]

    def elsewhere(path):
        """A link to a folder that no list has yet, as Music on another disk. A link back into a listed folder is only named: it would go round in circles."""
        to = os.path.join(os.path.realpath(path), b"")
        if any(to.startswith(r) or r.startswith(to) for r in real):
            return False
        real.append(to)
        return True

    tops = [Folder(r, 0) for r in roots]
    turns = deque(deque([t]) for t in tops)
    while turns:
        queue = turns.popleft()
        folder = queue.popleft()
        if folder.entries is None and not (folder.depth and folder.path in once):  # a folder with a list of its own is read once
            order.append(folder)
            folder.dirs, folder.files = [], []
            try:
                folder.entries = os.scandir(folder.path)
            except OSError:
                pass
        rest = False
        if folder.entries:
            try:
                for n, e in enumerate(folder.entries, 1):
                    path = os.path.join(folder.path, e.name)
                    if skipped(e.name) or path == ref:
                        pass
                    elif not generated(e.name, inside := is_folder(e)):
                        total += 1
                        if inside:
                            sub = Folder(path, folder.depth + 1, 4 if path in own else 1)
                            if e.is_symlink() and not elsewhere(path):
                                sub.entries = False
                            folder.dirs.append(sub)
                        elif len(folder.files) < limit:
                            folder.files.append(e.name)
                    if n == PORTION:  # a very big folder goes on in its next turn
                        rest = True
                        break
            except OSError:
                pass
            if not rest:
                folder.entries.close()
                folder.entries = False
        if not rest:  # many small lists take far more room than their names
            folder.dirs, folder.files, folder.count = tuple(folder.dirs), b"\n".join(folder.files), len(folder.files)
        if rest:
            queue.appendleft(folder)
        elif folder.depth == 0:  # from here on each folder of the home folder has its own turn, the user's own ones first
            turns.extend(deque([d]) for d in sorted(folder.dirs, key=lambda d: -d.weight))
        else:
            queue.extend(folder.dirs)
        if queue:
            turns.append(queue)
        if turns and (total > MOST or time.monotonic() > end):
            for folder in (q[0] for q in turns if q[0].entries):  # the ones only read in part
                folder.files, folder.count = b"\n".join(folder.files), len(folder.files)
            return tops, order, total, True
    return tops, order, total, False


def share(room, wants):
    """Splits room fairly: wants is [(wanted, weight)]; who wants less than a share gets all of it, the rest is split again."""
    got, left = [0] * len(wants), sorted(range(len(wants)), key=lambda i: wants[i][0] / wants[i][1])
    weights = sum(w for _, w in wants)
    for i in left:
        want, weight = wants[i]
        got[i] = min(want, room * weight // weights if weights else 0)
        room -= got[i]
        weights -= weight
    return got


def write(out, tops, room):
    todo = list(zip(tops, share(room, [(t.size, 1) for t in tops])))[::-1]
    while todo:
        folder, room = todo.pop()
        # the folder itself: its subfolders' names before its files
        names = [(b"d", os.path.basename(d.path)) for d in folder.dirs] + [(b"f", n) for n in (folder.files.split(b"\n") if folder.count else ())]
        parts = share(room, [(len(names), 4)] + [(d.size, d.weight) for d in folder.dirs])
        for kind, name in names[: parts[0]]:
            out.write(b"%s\t%d\t%s\n" % (kind, folder.depth + 1, os.path.join(folder.path, name)))
        todo.extend((d, n) for d, n in zip(folder.dirs, parts[1:]) if n)


def main():
    out, limit, seconds = sys.argv[1], int(sys.argv[2]), float(sys.argv[3])
    home = os.fsencode(os.path.expanduser("~"))
    roots = list(dict.fromkeys(os.fsencode(r).rstrip(b"/") or b"/" for r in sys.argv[4:]))
    tops, order, total, late = read(roots, home, limit, time.monotonic() + seconds)
    for folder in reversed(order):  # deepest first: how much is below each folder
        folder.size = len(folder.dirs) + folder.count + sum(d.size for d in folder.dirs)
    os.makedirs(os.path.dirname(out), exist_ok=True)
    for old in glob.glob(glob.escape(out) + ".*.tmp"):  # left by one that was killed
        try:
            if time.time() - os.path.getmtime(old) > 300:
                os.unlink(old)
        except OSError:
            pass
    part = f"{out}.{os.getpid()}.tmp"
    try:
        with open(part, "wb") as f:
            if late or total > limit:
                f.write(b"# %d%s\n" % (total, b"+" if late else b""))
            write(f, tops, limit)
        os.replace(part, out)
    finally:
        if os.path.exists(part):
            os.unlink(part)


if __name__ == "__main__":
    main()
