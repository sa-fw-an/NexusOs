"""AppImages (a whole program in one file) as apps: what is in the file, the copy in ~/Applications with its menu entry and icon,
and newer versions from GitHub. Nothing of a file is ever run to read it, and nothing from inside it is written to the disk except
its icon; the menu entry is written here, from a few checked lines. The menu entries are the only list of added files."""
import fnmatch, glob, hashlib, json, os, platform, re, shlex, shutil, struct, subprocess, urllib.error, urllib.parse, urllib.request

HOME = os.path.expanduser("~")
DATA = os.environ.get("XDG_DATA_HOME") or HOME + "/.local/share"
FOLDER, ENTRIES, ICONS = HOME + "/Applications", DATA + "/applications", DATA + "/nexusos/appimages"
PREFIX = "nexus-appimage-"
MACHINE = {"x86_64": 62, "aarch64": 183}.get(platform.machine())
OTHER_CPU = r"arm64|aarch64|armhf|armv7l?|i[36]86|ia32" if MACHINE == 62 else r"x86[-_]?64|amd64|armhf|armv7l?|i[36]86|ia32"
KEEP = r"(Name|GenericName|Comment|Keywords)(\[[A-Za-z_@.]+\])?|Categories|MimeType|StartupNotify|StartupWMClass|Terminal"  # the lines taken over from the file
REPO = r"[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+"


class Bad(Exception):
    """This file is no AppImage for this computer; args: the reason, "broken" or "other"."""


# ------------------------------------------------------------------ what is in the file
def elf(f):
    """(where the program part ends and the packed part begins, {section name: bytes}) from the ELF header."""
    h = f.read(64)
    if len(h) < 64 or h[:4] != b"\x7fELF" or h[5] != 1:
        raise Bad("broken")
    if struct.unpack_from("<H", h, 18)[0] != MACHINE:
        raise Bad("other")
    if h[4] != 2:
        raise Bad("broken")
    at, size, n, names = struct.unpack_from("<Q", h, 40)[0], *struct.unpack_from("<HHH", h, 58)
    if size != 64 or not 0 < n < 200:
        raise Bad("broken")
    f.seek(at)
    t = f.read(size * n)
    if len(t) != size * n or names >= n:
        raise Bad("broken")
    rows = [struct.unpack_from("<IIQQQQ", t, i * size) for i in range(n)]
    f.seek(rows[names][4])
    words = f.read(min(rows[names][5], 65536))
    out = {}
    for name, _, _, _, off, length in rows:
        w = words[name:].split(b"\0", 1)[0]
        if w == b".upd_info":
            f.seek(off)
            out[w.decode()] = f.read(min(length, 4096))
    return at + size * n, out


def inside(path, offset, *args, limit):
    """Lists or prints from the packed part. Output only: no file is made, so a name in it cannot point anywhere."""
    try:
        p = subprocess.Popen(["prlimit", "--as=1000000000", "--cpu=20", "unsquashfs", "-p", "1", "-o", str(offset), *args],
                             stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, env={**os.environ, "LC_ALL": "C"})
    except OSError:  # not installed: the file can be added all the same, under its own name
        return b""
    with p:
        out = p.stdout.read(limit + 1)
        p.kill()
    return out if len(out) <= limit else b""


def cat(path, offset, name, limit, links):
    for _ in range(5):  # a link to another file at the same place
        if name not in links:
            break
        name = os.path.normpath(links[name])
    if not name or name.startswith(("/", "..", "-")) or "\n" in name:
        return b""
    return inside(path, offset, "-no-wildcards", "-cat", path, name, limit=limit)


def words(raw):
    """The [Desktop Entry] part as {key: value}; control characters cannot end a line here, so a value stays one value."""
    out, on = {}, False
    for l in raw.decode("utf-8", "replace").split("\n"):
        if l.startswith("["):
            on = l.strip() == "[Desktop Entry]"
        elif on and "=" in l and not l.startswith("#"):
            k, v = l.split("=", 1)
            out.setdefault(k.strip(), "".join(c for c in v.strip() if c.isprintable())[:2000])
    return out


def tidy(name):
    """A readable name from the file name, for files that say nothing themselves."""
    n = re.sub(r"(?i)\.appimage$|[-_. ]*\(\d+\)", "", name)
    n = re.sub(r"(?i)[-_. ]+(v?\d+(\.\d+)+.*|linux|x86[-_]64|amd64|x64|aarch64|arm64)(?=[-_. ]|$)", "", n)
    return " ".join("".join(c if c.isprintable() else " " for c in n).split())[:60] or "AppImage"


def slug(s):
    return re.sub(r"[^A-Za-z0-9._-]+", "-", s).strip("-._")[:60] or hashlib.sha1(s.encode("utf-8", "replace")).hexdigest()[:10]


def source(path, upd):
    """"owner/repo" or "owner/repo@tag" and the name of the file there: from the file itself, or from where the browser loaded it."""
    f = upd.split(b"\0", 1)[0].decode("utf-8", "replace").strip().split("|")
    if f[0] == "gh-releases-zsync" and len(f) == 5 and re.fullmatch(REPO, f"{f[1]}/{f[2]}"):
        return f"{f[1]}/{f[2]}" + (f"@{f[3]}" if f[3] not in ("latest", "latest-all", "latest-pre") and re.fullmatch(r"[\w.+-]+", f[3]) else ""), f[4].removesuffix(".zsync")
    for a in ("user.xdg.origin.url", "user.xdg.referrer.url"):
        try:
            m = re.match(rf"https://github\.com/({REPO})/releases/", os.getxattr(path, a).decode("utf-8", "replace"))
        except OSError:
            continue
        if m:
            return m[1], os.path.basename(path)
    return "", ""


def read(path):
    """What the file says about itself. Raises Bad."""
    with open(path, "rb") as f:
        offset, sections = elf(f)
        f.seek(0)
        head = f.read(min(offset, 4_000_000))
        f.seek(offset)
        top = f.read(48)  # of the squashfs: its own length is at 40
        packed = top[:4] == b"hsqs" and len(top) == 48
        f.seek(0, 2)
        if offset + (struct.unpack_from("<Q", top, 40)[0] if packed else len(top) or 1) > f.tell():  # a download that stopped, or no AppImage at all
            raise Bad("broken")
    name = os.path.basename(path)
    m = re.search(r"(?<![\d.])v?(\d+(?:\.\d+)+)", re.sub(r"(?i)\.appimage$", "", name))
    a = {"name": tidy(name), "id": slug(tidy(name)), "version": m[1] if m else "", "icon": b"", "kind": "", "entry": {}, "args": [], "fuse2": b"libfuse.so.2" in head}
    a["source"], a["asset"] = source(path, sections.get(".upd_info", b""))
    a["asset"] = a["asset"] or name
    if not packed:
        return a
    links, files = {}, []
    for l in inside(path, offset, "-max-depth", "1", "-lln", path, limit=2_000_000).decode("utf-8", "surrogateescape").splitlines():
        m = re.match(r"([-l])\S+ .*?squashfs-root/(.+)$", l)
        if m:
            n, _, to = m[2].partition(" -> ") if m[1] == "l" else (m[2], "", "")
            files.append(n)
            if to:
                links[n] = to
    for n in sorted(f for f in files if f.endswith(".desktop")):
        e = words(cat(path, offset, n, 200_000, links))
        if e.get("Type", "Application") != "Application" or not e.get("Name"):
            continue
        a.update(name=e["Name"][:60], id=slug(n[:-8]), version=a["version"] or e.get("X-AppImage-Version", "").lstrip("v")[:40], entry={k: v for k, v in e.items() if re.fullmatch(KEEP, k)}, args=arguments(e.get("Exec", "")))
        a["entry"].setdefault("StartupWMClass", slug(n[:-8]))  # how its windows name themselves: the dock finds the app by it
        icon = e.get("Icon", "")
        for i in [f"{icon}.svg", f"{icon}.png", icon, ".DirIcon"]:
            if i in files:
                b = cat(path, offset, i, 8_000_000, links)
                a["kind"] = "png" if b[:8] == b"\x89PNG\r\n\x1a\n" else "svg" if b"<svg" in b[:4000] else ""
                if a["kind"]:
                    a["icon"] = b
                    break
        break
    return a


def arguments(line):
    """The options after the program: they only reach that program, and only plain ones are kept."""
    try:
        w = shlex.split(line.replace("\\\\", "\\"))
    except ValueError:
        return []
    while w and (w[0] == "env" or re.match(r"\w+=", w[0])):
        w.pop(0)
    return [x for x in w[1:] if re.fullmatch(r"%[fFuU]|-[A-Za-z0-9_./=:,@+-]*", x)][:20]


# ------------------------------------------------------------------ the added ones
def have_fuse2():
    return any(os.path.exists(f"{d}/libfuse.so.2") for d in ("/usr/lib", "/usr/lib64", "/usr/lib/x86_64-linux-gnu", "/usr/lib/aarch64-linux-gnu"))


def entry(i):
    return f"{ENTRIES}/{PREFIX}{i}.desktop"


def added(i=None):
    """The apps made from AppImages (or the one with this id, or None)."""
    out = []
    for p in sorted(glob.glob(glob.escape(ENTRIES) + "/" + PREFIX + "*.desktop")):
        try:
            with open(p, "rb") as f:
                e = words(f.read(200_000))
        except OSError:
            continue
        me = os.path.basename(p)[len(PREFIX):-8]
        file = f"{FOLDER}/{me}.AppImage"
        out.append({"id": me, "desktop": os.path.basename(p), "name": e.get("Name", me), "version": e.get("X-Nexus-Version", ""), "sha": e.get("X-Nexus-SHA256", ""), "source": e.get("X-Nexus-Source", ""),
                    "asset": e.get("X-Nexus-Asset", ""), "icon": e.get("Icon", ""), "file": file, "size": os.path.getsize(file) if os.path.exists(file) else 0})
    return out if i is None else next((a for a in out if a["id"] == i), None)


def sha(path):
    with open(path, "rb") as f:
        return hashlib.file_digest(f, "sha256").hexdigest()


def quoted(s):  # an argument of Exec: first the quoting of the argument, then that of the line (Desktop Entry Specification)
    return '"' + re.sub(r'(["`$\\])', r"\\\1", s).replace("\\", "\\\\").replace("%", "%%") + '"'


def put(data, path):
    with open(path + ".new", "wb") as f:
        f.write(data)
    os.replace(path + ".new", path)


def add(path, a, move=False, digest=None, version=None):
    """Copies the file to ~/Applications and writes its menu entry. One with the same id is replaced; if it runs, it goes on."""
    i = a["id"]
    for d in (FOLDER, ENTRIES, ICONS):
        os.makedirs(d, exist_ok=True)
    file, part = f"{FOLDER}/{i}.AppImage", f"{FOLDER}/.{i}.{os.getpid()}.part"
    old = added(i) or {}
    same = os.path.exists(file) and os.path.samefile(path, file)
    try:
        if move:
            os.replace(path, part)
        elif not same:
            if os.path.getsize(path) + 200_000_000 > shutil.disk_usage(FOLDER).free:
                raise OSError(28, os.strerror(28))
            subprocess.run(["cp", "--reflink=auto", "--", path, part], check=True, capture_output=True)
        digest = digest or sha(file if same else part)
        os.chmod(file if same else part, 0o755)
        if not same:
            os.replace(part, file)
    finally:
        if os.path.exists(part):
            os.unlink(part)
    for p in glob.glob(f"{glob.escape(ICONS)}/{i}.*"):
        os.unlink(p)
    icon = "application-x-executable"
    if a["icon"]:
        icon = f"{ICONS}/{i}.{a['kind']}"
        put(a["icon"], icon)
    e = {"Type": "Application", "Name": a["name"], **a["entry"], "Exec": " ".join([quoted(file), *a["args"]]), "TryExec": file.replace("\\", "\\\\"), "Icon": icon.replace("\\", "\\\\"),
         "X-Nexus-SHA256": digest, "X-Nexus-Version": version or a["version"], "X-Nexus-Source": a["source"] or old.get("source", ""), "X-Nexus-Asset": a["asset"] if a["source"] or not old.get("source") else old["asset"]}
    put(("[Desktop Entry]\n" + "".join(f"{k}={v}\n" for k, v in e.items() if v)).encode("utf-8", "replace"), entry(i))
    known()
    return added(i)


def remove(i):
    a = added(i)
    if not a:
        return
    if os.path.exists(a["file"]) and subprocess.run(["gio", "trash", "--", a["file"]], capture_output=True).returncode:
        os.unlink(a["file"])
    for p in [entry(i), *glob.glob(f"{glob.escape(ICONS)}/{glob.escape(i)}.*")]:
        os.unlink(p)
    known()


def known():
    subprocess.run(["update-desktop-database", "-q", ENTRIES], capture_output=True)


# ------------------------------------------------------------------ newer ones on GitHub (only when asked)
def ask(url):
    return urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "NexusOS"}), timeout=20)


def order(v):
    return [int(n) for n in re.findall(r"\d+", v)] if re.match(r"\d+(\.\d+)+", v) else []  # a date or a hash says nothing


def shape(name):  # a file name without its numbers: the same file in every release
    return re.sub(r"\d+(\.\d+)*", "#", re.sub(r"[-_. ]*\(\d+\)", "", name)).lower()


def newer(a):
    """{version, url, size, sha} of the newest release when it is another file than ours, else None. Raises OSError, ValueError."""
    repo, _, tag = a["source"].partition("@")
    if not re.fullmatch(REPO, repo):
        return None
    with ask(f"https://api.github.com/repos/{repo}/releases/" + (f"tags/{urllib.parse.quote(tag, safe='')}" if tag else "latest")) as r:
        rel = json.loads(r.read(8_000_000))
    fit = [x for x in rel["assets"] if x["name"].lower().endswith(".appimage") and not re.search(rf"(?i)(?<![a-z0-9])({OTHER_CPU})(?![a-z0-9])", x["name"])]
    same = [x for x in fit if fnmatch.fnmatchcase(x["name"], a["asset"]) or shape(x["name"]) == shape(a["asset"])] or (fit if len(fit) == 1 else [])
    if len(same) != 1:  # none, or several that it could be: no guessing
        return None
    x = same[0]
    want = (x.get("digest") or "").removeprefix("sha256:")
    version = str(rel["tag_name"]).lstrip("v")[:40]
    if (want == a["sha"] if want else x["size"] == a["size"]) or not x["browser_download_url"].startswith(f"https://github.com/{repo}/releases/download/"):
        return None
    if not tag and order(a["version"]) and order(version) and order(version) <= order(a["version"]):
        return None  # ours is a preview that is newer than the last finished one
    return {"version": version, "url": x["browser_download_url"], "size": x["size"], "sha": want, "repo": repo}


def update(a, n, progress):
    """Loads the newer file and puts it in the place of ours, when it is whole and the same app. Raises OSError, Bad."""
    part = f"{FOLDER}/.{a['id']}.{os.getpid()}.download"
    if n["size"] + 200_000_000 > shutil.disk_usage(FOLDER).free:
        raise OSError(28, os.strerror(28))
    h, got = hashlib.sha256(), 0
    try:
        with ask(n["url"]) as r, open(part, "wb") as f:
            while b := r.read(1 << 20):
                got += len(b)
                if got > n["size"]:
                    raise Bad("broken")
                f.write(b); h.update(b); progress(got * 100 // n["size"])
        if got != n["size"] or n["sha"] and h.hexdigest() != n["sha"]:
            raise Bad("broken")
        new = read(part)
        if new["id"] != a["id"]:
            raise Bad("different")
        new.update(source=a["source"], asset=a["asset"])
        return add(part, new, move=True, digest=h.hexdigest(), version=n["version"])
    finally:
        if os.path.exists(part):
            os.unlink(part)
