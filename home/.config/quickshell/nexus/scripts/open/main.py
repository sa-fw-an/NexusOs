#!/usr/bin/python3
"""nexus-open: for files and links that no installed program opens.

  nexus-open FILE|LINK...        opens it with a real program if there is one, else shows one window that says what is missing
  nexus-open act ID BUTTON       a button of that window (called by the shell, modules/ii/openWith)
  nexus-open close ID            the window was closed
  nexus-open offers              JSON for Settings > Apps: what can be installed, with sizes
  nexus-open offer NAME          the window for one offer, from Settings
  nexus-open get PACKAGE         installs a package of the system for the window "Install apps" and prints the number of the request
  nexus-open apps [check]        JSON for Settings > Apps: the apps made from AppImages; check also asks GitHub for newer ones
  nexus-open app update|remove ID   the window that asks first
  nexus-open mail [SERVICE]      shows or sets the mail service for mail links ("ask" = ask at the next link)
  nexus-open defaults            the list of default apps made from table.py

The window is one JSON file in $XDG_RUNTIME_DIR/nexus-open; the shell draws it and nothing stays running."""
import datetime as dt, email, email.policy, fcntl, hashlib, html, json, locale, mailbox, mmap, os, re, shutil, subprocess, sys, time, urllib.parse as up

HERE = os.path.dirname(os.path.realpath(__file__))
sys.path.insert(0, HERE)
import appimage, table
from table import KINDS, OFFERS, SERVICES, is_me

HOME = os.path.expanduser("~")
RUN = os.path.join(os.environ.get("XDG_RUNTIME_DIR") or f"/run/user/{os.getuid()}", "nexus-open")
CONF = os.path.join(os.environ.get("XDG_CONFIG_HOME") or HOME + "/.config", "nexusos/open.json")
PKG, REMINDER = HOME + "/.local/bin/nexus-pkg", HOME + "/.local/bin/nexus-reminder"
MAX = 20_000_000  # bytes read of a mail, calendar or contacts file


def T(text, *args):
    """A sentence for the window: the shell translates `text` and then fills in %1, %2 ..."""
    return [text, *map(str, args)]


def local_path(uri):
    """The path of a file address. A name can hold bytes that are no UTF-8 (M%FCller.txt), so nothing is replaced."""
    return os.fsdecode(up.unquote_to_bytes(up.urlsplit(uri).path))


def short(name, n=60):
    name = "".join(c if c.isprintable() else " " for c in name)  # line breaks and direction marks in file names
    return name if len(name) <= n else name[: n - 16] + "…" + name[-15:]


# ------------------------------------------------------------------ GLib (slow to load, so only when needed)
def gio():
    global Gio
    import gi
    gi.require_version("Gio", "2.0")
    from gi.repository import Gio
    return Gio


def app(did):
    import gi
    try:  # newer PyGObject keeps it in GioUnix
        gi.require_version("GioUnix", "2.0")
        from gi.repository import GioUnix as G
    except (ImportError, ValueError):
        G = gio()
    try:
        return G.DesktopAppInfo.new(did)
    except TypeError:  # not installed
        return None


def handler(mime, kind=None):
    """A real program for exactly this type: the chosen default, one of the table, or any that names the type itself.
    (By parent types Files would "open" a Word file as an archive and the editor a calendar.)"""
    d = gio().AppInfo.get_default_for_type(mime, False)
    apps = ([d] if d else []) + Gio.AppInfo.get_all_for_type(mime)
    named = [a for a in apps if not is_me(a.get_id()) and mime in (a.get_supported_types() or [])]
    chosen = user_choice(mime)
    if chosen and not is_me(chosen) and (a := app(chosen)):
        return a
    for i in KINDS.get(kind, {}).get("apps", []):
        if a := app(i):
            return a
    return named[0] if named else None


def user_choice(mime):
    cfg = os.environ.get("XDG_CONFIG_HOME") or HOME + "/.config"
    for f in ("hyprland-mimeapps.list", "mimeapps.list"):
        on = False
        try:
            for l in open(os.path.join(cfg, f), encoding="utf-8", errors="replace"):
                if l.startswith("["):
                    on = l.startswith("[Default Applications]")
                elif on and l.partition("=")[0].strip() == mime:
                    return next((i for i in l.partition("=")[2].strip().split(";") if i), None)
        except OSError:
            pass
    return None


def launch(a, uris):
    try:
        return a.launch_uris(uris, None)
    except Exception as e:  # GLib.Error: the program is broken or gone
        show(new("error", "error", T("%1 could not start", a.get_name()), T("Install it again or choose another program in Settings, Apps."), detail=str(e)))
        return False


def browse(url, *more):
    """Opens a web page, or files in the browser. Only the browser itself, never this program again."""
    for t in ("x-scheme-handler/https", "x-scheme-handler/http", "text/html"):
        a = handler(t)
        if a:
            return launch(a, [url, *more])
    if url.startswith("http"):  # the link opens by itself when the browser is there
        offer("firefox", T("There is no web browser yet"), T("%1 opens web pages. It is free.", OFFERS["firefox"]["name"]), [url], "page", [button("copy", "Copy the link")])
    else:
        o, name = OFFERS["firefox"]["name"], short(os.path.basename(local_path(url)))
        offer("firefox", T("There is no web browser yet"), T("%1 opens “%2” and %3 more. It is free.", o, name, len(more)) if more else T("%1 opens “%2”. It is free.", o, name), [url, *more], "page")
    return True


def edit(uris):
    a = handler("text/plain", "text")
    if a:
        return launch(a, uris)
    if shutil.which("kitty") and shutil.which("micro"):
        subprocess.Popen(["kitty", "-e", "micro", *map(local_path, uris)], start_new_session=True)
        return True
    return False


# ------------------------------------------------------------------ the window
def new(kind, icon, title, text, **more):
    return dict({"kind": kind, "icon": icon, "title": title, "text": text, "rows": [], "body": "", "note": None, "detail": "", "busy": False, "buttons": [], "uris": []}, **more)


def button(i, label, *args, main=False):
    return {"id": i, "label": T(label, *args), "main": main}


def rpath(i):
    if not re.fullmatch(r"[0-9a-f]{12}", i):
        sys.exit("nexus-open: bad id")
    return os.path.join(RUN, i + ".json")


def load(i):
    try:
        with open(rpath(i), encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


def save(r):
    os.makedirs(RUN, mode=0o700, exist_ok=True)
    replace(rpath(r["id"]), r)


def replace(path, value, **how):
    """Writes the file in one step, under a name of its own: the same link may be opened twice at the same moment."""
    new = f"{path}.{os.getpid()}.new"
    with open(new, "w", encoding="utf-8") as f:
        json.dump(value, f, ensure_ascii=False, **how)
    os.replace(new, path)


def fill(t):
    return re.sub(r"%([1-9])", lambda m: t[int(m[1])] if int(m[1]) < len(t) else m[0], t[0])  # in one go: a file may be called "%2"


def working(r):
    """Is somebody still at it? A program that was killed leaves its window at "Installing…"."""
    try:
        with open(f"/proc/{int(r['pid'])}/cmdline", "rb") as f:
            if os.path.basename(__file__).encode() in f.read():
                return True
    except (KeyError, ValueError, OSError):
        pass
    try:
        return subprocess.run(["systemctl", "--user", "is-active", "--quiet", UNIT], timeout=5).returncode == 0
    except (OSError, subprocess.TimeoutExpired):
        return False


def show(r):
    r.setdefault("id", hashlib.sha1(json.dumps([r["kind"], r["title"], r["uris"]]).encode()).hexdigest()[:12])
    old = load(r["id"])
    if old and old.get("busy") and working(old):  # the same question while its program is being installed: just bring the window back
        r = {**old, "closed": False}
    r["buttons"] = r["buttons"] or [button("close", "Close", main=True)]
    save(r)
    try:
        ok = subprocess.run(["qs", "-c", "nexus", "ipc", "call", "openWith", "ask", r["id"]], capture_output=True, text=True, timeout=5)
        if ok.returncode == 0 and "ok" in ok.stdout:
            return
    except (OSError, subprocess.TimeoutExpired):
        pass
    say(fill(r["title"]), fill(r["text"]))  # the shell is restarting or is not there


def say(title, body=""):
    try:
        subprocess.run(["notify-send", "-a", "NexusOS", "-i", "dialog-information", "--", title, html.escape(body)], stderr=subprocess.DEVNULL, timeout=5)
    except (OSError, subprocess.TimeoutExpired):
        print(title, body, sep="\n", file=sys.stderr)


def conf():
    try:
        with open(CONF, encoding="utf-8") as f:
            c = json.load(f)
        return c if isinstance(c, dict) else {}
    except (OSError, ValueError):
        return {}


def remember(**kv):
    c = {**conf(), **kv}
    os.makedirs(os.path.dirname(CONF), exist_ok=True)
    if not conf() and os.path.exists(CONF):  # damaged: keep what is in it
        shutil.copyfile(CONF, CONF + ".broken")
    replace(CONF, c, indent=2)


# ------------------------------------------------------------------ offers
def backend():
    r = subprocess.run([PKG, "backend"], capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else ""


def installed(o):
    if o.get("package"):  # any package of the system (get)
        return subprocess.run([PKG, "version", o["arch"][0]], capture_output=True, text=True).stdout.strip() != ""
    if o.get("test") == "fuse2":  # a library: its folder is not the same everywhere
        return appimage.have_fuse2()
    return os.path.exists(o["test"]) if o.get("test") else any(app(i) for i in o["ids"])


def mb(n):
    n = n / 1_000_000
    return f"{n / 1000:.1f} GB" if n >= 1000 else f"{max(1, round(n))} MB"


def size(o):
    """(download, disk) in bytes of what is not installed yet, or None when the package lists do not know it."""
    b = backend()
    if not b:
        return None
    try:
        r = subprocess.run([PKG, "size", *o[b]], capture_output=True, text=True, timeout=20)
        f = r.stdout.split()
        if "snap" in f and o.get("snap"):  # the wrapper itself is small; the snap store packs what it downloads, and it stays packed
            return o["snap"] * 1_000_000, o["snap"] * 1_000_000, True
        return int(f[0]), int(f[1]), False
    except (ValueError, IndexError, OSError, subprocess.TimeoutExpired):
        return None


def cost(o):
    s = size(o)
    if s is None:
        return None
    if s[2]:
        return T("Ubuntu delivers it as a snap: about %1, and up to %2 more when it is the first snap here.", mb(s[0]), "1 GB")
    if o["memory"]:
        return T("Downloads %1, takes %2 on the disk and about %3 of memory while it is open.", mb(s[0]), mb(s[1]), f"{o['memory']} MB")
    return T("Downloads %1, takes %2 on the disk.", mb(s[0]), mb(s[1]))


def offer(key, title, text, uris, kind, extra=()):
    o = OFFERS[key]
    note = cost(o)
    r = new(kind, "download", title, text, note=note or T("%1 is not in the program list of this computer.", o["name"]), uris=uris, offer=key)
    r["buttons"] = [button("close", "Not now"), *extra] + ([button("install", "Install %1", o["name"], main=True)] if note else [button("updates", "Open Updates", main=True)])
    show(r)


# ------------------------------------------------------------------ files
def mime_of(path):
    i = gio().File.new_for_path(path).query_info("standard::content-type,standard::size", 0, None)
    m = i.get_content_type() or "application/octet-stream"
    stem, _, ext = os.path.basename(path).lower().rpartition(".")
    if stem and ext in table.BY_NAME and (table.kind_of(m) in ("unknown", "machine") or m in ("application/x-coff", "text/x-vhdl", "text/plain", "application/x-tgif", "application/zip", "application/vnd.ms-office", "model/x.stl-ascii")):
        m = table.BY_NAME[ext]
    if m == "application/octet-stream" and i.get_size() == 0:
        m = "application/x-zerosize"
    return m


def texty(path):
    try:
        with open(path, "rb") as f:
            b = f.read(65536)
    except OSError:
        return False
    if not b or b[:2] in (b"\xff\xfe", b"\xfe\xff"):
        return True
    if b"\0" in b:
        return False
    return sum(c < 9 or 13 < c < 32 and c != 27 for c in b) * 100 < len(b)


def open_all(args):
    groups = {}  # several files at once (Files passes the whole selection): one window per kind
    for a in args:
        if re.match(r"(?i)[a-z][a-z0-9+.\-]*:", a) and not a.lower().startswith("file:") and not os.path.exists(a):
            open_link(a)
            continue
        path = local_path(a) if a.lower().startswith("file:") else os.path.abspath(a)
        name = short(os.path.basename(path) or path)
        if not os.path.lexists(path):
            show(new("error", "help", T("“%1” is not there any more", name), T("It was moved, renamed or deleted.")))
        elif not os.path.exists(path):
            show(new("error", "link_off", T("“%1” points to something that is gone", name), T("The file or drive it belongs to is not there.")))
        elif not os.access(path, os.R_OK):
            show(new("error", "lock", T("You may not open “%1”", name), T("It belongs to another user. Ask its owner, or copy it with administrator rights.")))
        elif os.path.isdir(path):
            launch(app(table.FILES) or handler("inode/directory"), [gio().File.new_for_path(path).get_uri()])
        else:
            m = mime_of(path)
            groups.setdefault((table.kind_of(m), m), []).append(path)
    merged = {}
    for (k, m), paths in groups.items():
        merged.setdefault(k if k != "unknown" else (k, m), (k, m, []))[2].extend(paths)
    for k, m, paths in merged.values():
        open_files(k, m, paths)


def open_files(kind, mime, paths):
    K = KINDS[kind]
    uris = [gio().File.new_for_path(p).get_uri() for p in paths]
    name = short(os.path.basename(paths[0]))
    do = K.get("do", "offer")
    a = None if kind in ("text", "unknown", "web", "shortcut") else handler(mime, kind)
    if a and not is_me(a.get_id()):
        return launch(a, uris)
    if kind == "table" and conf().get("table") == "text":
        return edit(uris)
    if do == "offer":
        o = OFFERS[K["offer"]]
        many = T("%1 opens “%2” and %3 more. It is free.", o["name"], name, len(paths) - 1) if len(paths) > 1 else T("%1 opens “%2”. It is free.", o["name"], name)
        return offer(K["offer"], T(K["what"] + " need a program"), many, uris, kind, [button("text", "Open as text")] if K.get("text") else [button("preview", "Show the preview")] if K.get("preview") else [])
    if do == "text":
        return edit(uris) or show(new(kind, "edit_off", T("There is no text editor"), T("Choose one in Settings, Apps."), uris=uris))
    if do == "browser":
        return browse(*uris)
    if do == "unknown":
        if a := handler(mime):
            return launch(a, uris)
        if mime.startswith("text/") or texty(paths[0]):
            return edit(uris)
        t = T("This is a program or a part of one, not a document.") if mime.startswith("application/x-") and mime.endswith(("executable", "sharedlib")) else T("Its name does not say what made it. Ask the person it came from which program it is for.")
        return show(new(kind, "help", T("No program knows “%1”", name), t, uris=uris, buttons=[button("folder", "Show in Files"), button("text", "Open as text"), button("close", "Close", main=True)]))
    for p, u in zip(paths, uris):
        {"event": see_events, "contacts": see_contacts, "letter": see_letter, "link": see_link, "pdf": to_pdf, "program": see_program, "package": see_package, "vpn": see_vpn, "say": see_say}[do](kind, p, u)


def preview(path):
    """The finished picture that cameras put into their raw files: the largest normal JPEG in it, as a file of the cache."""
    best, size = None, 0
    try:
        with open(path, "rb") as f, mmap.mmap(f.fileno(), 0, access=mmap.ACCESS_READ) as m:
            at = m.find(b"\xff\xd8\xff")
            while at >= 0:
                p, area = at + 2, 0
                while p + 9 < len(m) and m[p] == 0xFF and m[p + 1] != 0xDA:  # the parts before the picture data
                    if m[p + 1] in (0xC0, 0xC1, 0xC2):  # not C3: that is the raw picture itself
                        area = int.from_bytes(m[p + 5:p + 7], "big") * int.from_bytes(m[p + 7:p + 9], "big")
                    p += 2 + max(2, int.from_bytes(m[p + 2:p + 4], "big"))
                if area > size and p + 9 < len(m) and m[p + 1] == 0xDA:
                    q = m.find(b"\xff\xd9", p)
                    if q > 0:
                        best, size = (at, q + 2), area
                at = m.find(b"\xff\xd8\xff", at + 3)
            if not best:
                return None
            d = os.path.join(RUN, "preview", hashlib.sha1(os.path.abspath(path).encode("utf-8", "surrogateescape")).hexdigest()[:8])  # in memory, gone at sign-out
            os.makedirs(d, mode=0o700, exist_ok=True)
            out = os.path.join(d, os.path.splitext(os.path.basename(path))[0][:120] + ".jpg")
            with open(out, "wb") as w:
                w.write(m[best[0]:best[1]])
            return out
    except (OSError, ValueError):
        return None


def see_say(kind, path, uri):
    K = KINDS[kind]
    b = [button("search", "Search the web")] if K.get("search") else []
    show(new(kind, "info", T(K["title"]), T(K["say"], short(os.path.basename(path))), uris=[uri], buttons=b + [button("close", "Close", main=True)]))


def see_vpn(kind, path, uri):
    K = KINDS[kind]
    show(new(kind, "vpn_key", T(K["title"]), T(K["say"], short(os.path.basename(path))), uris=[uri], buttons=[button("text", "Open as text"), button("network", "Open Network settings", main=True)]))


def see_program(kind, path, uri):
    name = short(os.path.basename(path))
    try:
        a = appimage.read(path)
    except appimage.Bad as e:
        other = e.args[0] == "other"
        return show(new(kind, "broken_image", T("“%1” cannot run here", name) if other else T("“%1” is damaged", name), T("It is made for another kind of processor. Look for the file with “x86_64” in its name." if os.uname().machine == "x86_64" else "It is made for another kind of processor.") if other
                        else T("Load it again: the download may have stopped too early."), uris=[uri]))
    there = appimage.added(a["id"])
    r = new(kind, "deployed_code", None, None, uris=[uri], app=a["id"])
    title = short(a["name"])
    if there and appimage.sha(path) == there["sha"]:
        r.update(title=T("“%1” is in your apps", title), text=T("You find it in Spotlight and on the app screen."), buttons=[button("close", "Close"), button("removeapp", "Remove from apps"), button("openapp", "Start it", main=True)])
        return show(r)
    r["rows"] = [[T("Version"), T(f"{there['version']} → {a['version']}" if there and there["version"] and there["version"] != a["version"] else a["version"])]] if a["version"] else []
    fuse = a["fuse2"] and not appimage.have_fuse2()
    add = button("fuse", "Install FUSE 2", main=True) if fuse else button("addapp", "Replace it" if there else "Add to apps", main=True)
    r.update(title=T("“%1” is already in your apps", title) if there else T("“%1” is a program in one file", title),
             text=T("Replace it with this file? Its settings stay.") if there else T("Use it only if you know where it comes from: it can read and change all your files. In your apps it gets an icon and a place in Spotlight."),
             note=T("Programs of this kind need the small program FUSE 2, which is missing here.") if fuse else None, buttons=[button("close", "Cancel"), button("run", "Only start it"), add])
    show(r)


def add_app(r):
    r.update(busy=True, pid=os.getpid(), note=T("Copying…")); save(r)
    path = local_path(r["uris"][0])
    try:
        a = appimage.add(path, appimage.read(path))
    except (OSError, subprocess.CalledProcessError, appimage.Bad) as e:
        r.update(busy=False, note=T("There is not enough room on the disk.") if getattr(e, "errno", 0) == 28 else T("It could not be added."), detail=str(getattr(e, "stderr", None) or e)); save(r); return
    r.update(busy=False, icon="check_circle", title=T("“%1” is in your apps", short(a["name"])), text=T("You find it in Spotlight and on the app screen."), rows=[], note=None, buttons=[button("close", "Close"), button("openapp", "Start it", main=True)])
    if not os.path.samefile(path, a["file"]):
        r.update(note=T("Your apps have their own copy, so the file you opened is no longer needed.")); r["buttons"].insert(1, button("trash", "Move the file to the trash"))
    save(r)


def app_window(what, i):
    a = appimage.added(i)
    if not a:
        return show(new("error", "help", T("“%1” is not there any more", short(i)), T("It was moved, renamed or deleted.")))
    r = new("app-" + what, "delete", T("Remove “%1” from your apps?", short(a["name"])), T("The program goes to the trash. What you made with it stays."), app=i, buttons=[button("close", "Cancel"), button("removeapp", "Remove", main=True)])
    if what == "update":
        r.update(icon="sync", title=T("Is there a newer “%1”?", short(a["name"])), text=T("Asking GitHub…"), busy=True, pid=os.getpid(), id=hashlib.sha1(f"update{i}".encode()).hexdigest()[:12])
        show(r)
        r.update(busy=False, buttons=[button("close", "Close", main=True)])
        try:
            n = appimage.newer(a)
        except (OSError, ValueError, KeyError) as e:
            r.update(text=T("GitHub did not answer. Try again later."), detail=str(e))
        else:
            r.update(text=T("You have the newest one.") if not n else T("Version %1 is there. It comes from github.com/%2 and is %3 to download. It replaces the one you have; its settings stay.", short(n["version"]), n["repo"], mb(n["size"])))
            if n:
                r.update(newer=n, title=T("Update “%1”?", short(a["name"])), buttons=[button("close", "Not now"), button("updateapp", "Update", main=True)])
        return save(r) if os.path.exists(rpath(r["id"])) else None
    show(r)


def update_app(i):
    """In its own unit, as an installation: it goes on without the window."""
    r = load(i)
    a = r and appimage.added(r["app"])
    if not a:
        return
    r["pid"] = os.getpid(); save(r)
    last = [-1]

    def progress(percent):
        if percent // 5 != last[0] and (c := load(i)):
            last[0] = percent // 5
            c["note"] = T("Downloading… %1 %", percent); save(c)
    try:
        appimage.update(a, r["newer"], progress)
    except (OSError, appimage.Bad) as e:
        why = {"broken": "The file arrived damaged and was not used. You still have the old one.", "other": "The newer file is for another kind of processor. You still have the old one.",
               "different": "The newer file is another program. You still have the old one."}.get(e.args[0] if isinstance(e, appimage.Bad) else "", "It could not be downloaded. You still have the old one.")
        r = load(i) or r
        return fail(r, T("There is not enough room on the disk.") if getattr(e, "errno", 0) == 28 else T(why))
    r = load(i) or r
    r["busy"] = False
    if os.path.exists(rpath(i)):
        save(r); close(i)
    say(fill(T("“%1” is up to date", a["name"])))


def apps(check):
    out = appimage.added()
    if check:
        from concurrent.futures import ThreadPoolExecutor

        def ask(a):
            try:
                n = appimage.newer(a) if a["source"] else None
                return {"newer": n["version"]} if n else {}
            except (OSError, ValueError, KeyError):
                return {"silent": True}
        with ThreadPoolExecutor(4) as pool:
            for a, n in zip(out, pool.map(ask, out)):
                a.update(n)
    print(json.dumps([{**a, "size": mb(a["size"]) if a["size"] else ""} for a in out]))


def see_package(kind, path, uri):
    if backend() != "ubuntu":
        return see_say(kind, path, uri)
    show(new(kind, "deployed_code", T("Install this program?"), T("“%1” gets full rights over this computer while it installs. Do it only if you know where it comes from.", short(os.path.basename(path))),
             uris=[uri], buttons=[button("close", "Cancel"), button("installfile", "Install", main=True)]))


def to_pdf(kind, path, uri):
    a = handler("application/pdf", "pdf")
    if not a or not shutil.which("gs"):
        return edit([uri])
    d = os.path.join(RUN, "pdf")
    os.makedirs(d, mode=0o700, exist_ok=True)
    for old in os.scandir(d):  # copies from other days
        if time.time() - old.stat().st_mtime > 86400:
            os.unlink(old.path)
    s = os.stat(path)
    name = os.path.basename(path)[-80:]
    while len(os.fsencode(name)) > 200:  # a name has room for 255 bytes, and a letter can take three or four
        name = name[1:]
    out = os.path.join(d, hashlib.sha1(os.fsencode(f"{path}{s.st_mtime_ns}{s.st_size}")).hexdigest()[:8] + "-" + name + ".pdf")
    if not os.path.exists(out):
        part = f"{out}.{os.getpid()}.new"
        try:  # 512 MB of memory and one minute: a broken or hostile file must not take the computer with it
            r = subprocess.run(["prlimit", "--as=1000000000", "gs", "-q", "-dSAFER", "-dBATCH", "-dNOPAUSE", "-dEPSCrop", "-sDEVICE=pdfwrite", "-sOutputFile=" + part.replace("%", "%%"), "-f", path], capture_output=True, timeout=60)
            if r.returncode or not os.path.getsize(part):
                raise OSError
            os.replace(part, out)
        except (OSError, subprocess.TimeoutExpired):
            if os.path.exists(part):
                os.unlink(part)
            return show(new(kind, "broken_image", T("“%1” cannot be shown", short(os.path.basename(path))), T("The file is damaged or much too large."), uris=[uri], buttons=[button("text", "Open as text"), button("close", "Close", main=True)]))
    launch(a, [gio().File.new_for_path(out).get_uri()])


def see_link(kind, path, uri):
    """.url (Windows) and .webloc (Mac) hold a web address; .lnk points into somebody's Windows disk."""
    url = ""
    try:
        with open(path, "rb") as f:
            raw = f.read(65536)
        if path.lower().endswith(".webloc"):
            import plistlib
            url = plistlib.loads(raw).get("URL", "")
        elif m := re.search(r"(?im)^\s*URL\s*=\s*(\S.*?)\s*$", raw.decode("utf-16" if raw[:2] in (b"\xff\xfe", b"\xfe\xff") else "utf-8", "replace")):
            url = m[1]
    except Exception:  # plistlib raises many kinds
        pass
    if re.match(r"(?i)https?://", str(url)):
        return browse(url)
    show(new(kind, "link_off", T("This is a shortcut from another computer"), T("“%1” only points to a file there. Ask for the file itself.", short(os.path.basename(path))), uris=[uri], buttons=[button("close", "Close", main=True)]))


def read(path):
    with open(path, "rb") as f:
        return f.read(MAX)


# ------------------------------------------------------------------ calendar, contacts, mail files
def clock():
    """How to write the time of a datetime. AM and PM are written here: many languages have no words for them."""
    try:
        with open(HOME + "/.config/nexusos/config.json", encoding="utf-8") as f:
            if "ap" in json.load(f)["time"]["format"].lower():
                return lambda t: f"{t.hour % 12 or 12}:{t.minute:02d} {'AM' if t.hour < 12 else 'PM'}"
    except (OSError, ValueError, KeyError, TypeError, AttributeError):
        pass
    return lambda t: f"{t.hour:02d}:{t.minute:02d}"


def say_when(e, start=None):
    try:
        locale.setlocale(locale.LC_TIME, "")  # the names of days and months
    except locale.Error:
        pass
    s = start or e["start"]
    t = s + (e["end"] - e["start"])
    if e["allday"]:
        t -= dt.timedelta(days=1)
        return s.strftime("%A, %-d %B %Y") + (t.strftime(" – %A, %-d %B %Y") if t > s else "")
    s, t, c = s.astimezone(), t.astimezone(), clock()
    return s.strftime("%A, %-d %B %Y, ") + c(s) + (" – " + c(t) if t.date() == s.date() and t > s else t.strftime(" – %A, %-d %B %Y, ") + c(t) if t > s else "")


def rule_words(rule):
    m = re.search(r"FREQ=(DAILY|WEEKLY|MONTHLY|YEARLY)", rule)
    if not m:
        return T("Repeats")
    n = re.search(r"INTERVAL=(\d+)", rule)
    if n and n[1] != "1":
        return T({"DAILY": "Every %1 days", "WEEKLY": "Every %1 weeks", "MONTHLY": "Every %1 months", "YEARLY": "Every %1 years"}[m[1]], n[1])
    return T({"DAILY": "Every day", "WEEKLY": "Every week", "MONTHLY": "Every month", "YEARLY": "Every year"}[m[1]])


def see_events(kind, path, uri):
    import ics
    ev = ics.events(ics.decode(read(path)))
    name = short(os.path.basename(path))
    if not ev:
        return show(new(kind, "event_busy", T("There is no event in “%1”", name), T("The file is damaged or empty."), uris=[uri], buttons=[button("text", "Open as text"), button("close", "Close", main=True)]))
    now = dt.datetime.now(dt.timezone.utc)
    nxt, rules = [], 0
    for e in ev:  # repeating events take time to work out, so not more than 2000 of them
        rules += bool(e["rule"])
        if not e["rule"] or rules <= 2000:
            nxt.append((e, ics.upcoming(e, now) or ics.upcoming(e, now, running=True)))
    rows, buttons = [], [button("close", "Close")]
    web = {"gmail": "google", "outlook": "outlook", "office365": "office365"}.get(conf().get("mail", ""), "google")
    if len(ev) == 1:
        e, n = nxt[0]
        rows.append([T("When"), T("%1", say_when(e, n if isinstance(n, dt.date) else None))])
        if e["zone"]:
            rows.append([T("Time zone"), T("%1 is not known here. The time is shown as it stands in the file.", short(e["zone"], 40))])
        if e["rule"]: rows.append([T("Repeats"), rule_words(e["rule"])])
        if e["place"]: rows.append([T("Where"), T("%1", short(e["place"], 200))])
        if e["who"]: rows.append([T("From"), T("%1", short(e["who"], 80))])
        title = T("%1", short(e["title"], 100)) if e["title"] else T("Event without a name")
        body = e["text"][:4000]
        past = n is None
        if e["cancelled"]:
            text = T("This meeting was cancelled.")
        elif past:
            text = T("This event is over.")
        else:
            soon = isinstance(ics.upcoming(e, now), dt.date) and not e["zone"]
            text = T("NexusOS has no calendar that keeps events. It can remind you, or add the event to your calendar on the web.") if soon \
                else T("NexusOS has no calendar that keeps events. It can add the event to your calendar on the web.")
            buttons.append(button("web:" + web, {"google": "Add to Google Calendar", "outlook": "Add to Outlook.com", "office365": "Add to Outlook"}[web]))
            if soon:
                buttons.append(button("remind", "Remind me", main=True))
        r = new(kind, "event_busy" if e["cancelled"] else "event", title, text, rows=rows, body=body, uris=[uri])
    else:
        coming = sorted(((e, n) for e, n in nxt if isinstance(n, dt.date) and not e["cancelled"]), key=lambda x: x[1].astimezone().strftime("%Y%m%d%H%M") if isinstance(x[1], dt.datetime) else x[1].strftime("%Y%m%d"))
        for e, n in coming[:30]:
            rows.append([T("%1", short(e["title"], 80) or "–"), T("%1", say_when(e, n))])
        text = T("%1 events, %2 still to come. NexusOS can show them: add the file in Settings, Calendars. Thunderbird or your calendar on the web can import it.", len(ev), len(coming))
        r = new(kind, "event", T("Calendar “%1”", name), text, rows=rows, uris=[uri])
        if not installed(OFFERS["mail"]):
            buttons.append(button("offer:mail", "Get Thunderbird"))
        if web == "google":
            buttons.append(button("import:google", "Open Google Calendar", main=True))
    r["buttons"] = buttons
    show(r)


def event_url(e, start, service):
    f = "%Y%m%d" if e["allday"] else "%Y%m%dT%H%M%SZ"
    end = start + (e["end"] - e["start"])
    q = lambda s, n: up.quote(s[:n], safe="")
    if service == "google":
        s, t = (x.strftime(f) if e["allday"] else x.astimezone(dt.timezone.utc).strftime(f) for x in (start, end))
        u = f"https://calendar.google.com/calendar/render?action=TEMPLATE&text={q(e['title'], 300)}&dates={s}/{t}&location={q(e['place'], 300)}&details={q(e['text'], 1500)}"
        return u + (f"&recur={q('RRULE:' + e['rule'], 300)}" if e["rule"] else "")
    host = "outlook.office.com" if service == "office365" else "outlook.live.com"
    s, t = (x.isoformat() if e["allday"] else x.astimezone(dt.timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ") for x in (start, end))
    return f"https://{host}/calendar/0/deeplink/compose?path=/calendar/action/compose&rru=addevent&subject={q(e['title'], 300)}&startdt={s}&enddt={t}&location={q(e['place'], 300)}&body={q(e['text'], 1500)}" + ("&allday=true" if e["allday"] else "")


def see_contacts(kind, path, uri):
    import ics
    c = ics.contacts(ics.decode(read(path)))
    name = short(os.path.basename(path))
    if not c:
        return show(new(kind, "person_off", T("There is no contact in “%1”", name), T("The file is damaged or empty."), uris=[uri], buttons=[button("text", "Open as text"), button("close", "Close", main=True)]))
    if len(c) == 1:
        p = c[0]
        rows = [[T("Company"), T("%1", p["org"])]] if p["org"] and p["org"] != p["name"] else []
        rows += [[T("Phone"), T("%1", short(x))] for x in p["phones"]] + [[T("Mail"), T("%1", short(x))] for x in p["mails"]] + ([[T("Address"), T("%1", short(p["place"], 200))]] if p["place"] else [])
        r = new(kind, "person", T("%1", short(p["name"], 80) or name), T("NexusOS has no address book. Import the file into your contacts on the web or on your phone."), rows=rows, uris=[uri])
    else:
        rows = [[T("%1", short(p["name"], 60) or "–"), T("%1", ", ".join((p["phones"] + p["mails"])[:3]))] for p in c[:100]]
        r = new(kind, "group", T("%1 contacts", len(c)), T("NexusOS has no address book. Import the file into your contacts on the web or on your phone."), rows=rows, uris=[uri])
    r["buttons"] = [button("close", "Close"), button("import:contacts", "Open Google Contacts")] + ([button("copy", "Copy", main=True)])
    r["copy"] = "\n".join("\t".join([p["name"], *p["phones"], *p["mails"]]) for p in c)
    show(r)


def letter(path):
    if mime_of(path) == "application/mbox":
        box = mailbox.mbox(path, create=False)
        first = next(iter(box), None)
        return email.message_from_bytes(first.as_bytes() if first else b"", policy=email.policy.default), len(box)
    with open(path, "rb") as f:
        return email.message_from_binary_file(f, policy=email.policy.default), 1


def parts(m, top=True):
    """The attachments. A mail in the mail is one of them, as a whole."""
    if not top and m.get_content_type() == "message/rfc822":
        return [m]
    if m.is_multipart():
        return [x for p in m.get_payload() for x in parts(p, False)]
    return [m] if m.get_filename() or m.get_content_disposition() == "attachment" else []


def part_name(p):
    if p.get_content_type() == "message/rfc822" and not p.get_filename():
        return (re.sub(r"[/\\]", "-", str(p.get_payload(0).get("Subject") or "")) or "mail") + ".eml"
    return p.get_filename() or "attachment"


def words_of(p):
    try:
        return p.get_content()
    except LookupError:  # a character set nobody knows
        raw = p.get_payload(decode=True)
        for c in ("utf-8", str(p.get_content_charset()).removeprefix("x-")):
            try:
                return raw.decode(c)
            except (UnicodeDecodeError, LookupError):
                pass
        return raw.decode("cp1252", "replace")


def see_letter(kind, path, uri):
    try:
        m, count = letter(path)
        head = {k: str(m.get(k) or "") for k in ("Subject", "From", "To", "Date")}
        b = m.get_body(("plain", "html"))
        body = words_of(b) if b is not None else ""
        if not body.strip() and (other := m.get_body(("html",))) is not None:  # the plain text is there but empty
            b, body = other, words_of(other)
        if b is not None and b.get_content_type() == "text/html":
            body = html.unescape(re.sub(r"(?s)<[^>]*>", "", re.sub(r"(?i)<(br|/p|/div|/tr|/h\d)[^>]*>", "\n", re.sub(r"(?is)<(style|script|head).*?</\1>", "", body))))
        att = parts(m)
        names = [short(part_name(p), 50) for p in att]
    except Exception:  # damaged mails raise all kinds of errors in the standard library
        m, count, head, body, names = None, 0, {}, "", []
    if not any(head.values()):
        return show(new(kind, "mail_off", T("“%1” cannot be read as a mail", short(os.path.basename(path))), T("The file is damaged or empty."), uris=[uri], buttons=[button("text", "Open as text"), button("close", "Close", main=True)]))
    rows = [[T(k), T("%1", short(head[k], 200))] for k in ("From", "To", "Date") if head[k]] + ([[T("Attachments"), T("%1", ", ".join(names))]] if names else [])
    text = T("The first of %1 mails in this file. Thunderbird shows them all.", count) if count > 1 else T("")
    r = new(kind, "mail", T("%1", short(head["Subject"], 120)) if head["Subject"] else T("Mail without a subject"), text, rows=rows, body=re.sub(r"\n\s*\n\s*\n+", "\n\n", body.replace("\r", "")).strip()[:20000], uris=[uri])
    r["buttons"] = [button("close", "Close", main=not names)] + ([button("offer:mail", "Get Thunderbird")] if not installed(OFFERS["mail"]) else []) + ([button("attachments", "Save attachments", main=True)] if names else [])
    show(r)


def save_attachments(r):
    path = local_path(r["uris"][0])
    m, _ = letter(path)
    d = subprocess.run(["xdg-user-dir", "DOWNLOAD"], capture_output=True, text=True).stdout.strip() or HOME + "/Downloads"
    base = out = os.path.join(d, safe(re.sub(r"[/\\]", "-", str(m.get("Subject") or "")) or os.path.basename(path)))
    n = 1
    while os.path.exists(out):
        n += 1
        out = f"{base} ({n})"
    os.makedirs(out)
    used = set()
    for p in parts(m):
        f = safe(part_name(p))
        stem, ext = os.path.splitext(f)
        i = 1
        while f.lower() in used:
            i += 1
            f = f"{stem} ({i}){ext}"
        used.add(f.lower())
        if p.get_content_type() == "message/rfc822":
            p = p.get_payload(0)
            c = p.as_bytes(policy=p.policy.clone(refold_source="none"))
        else:
            c = p.get_payload(decode=True)
        with open(os.path.join(out, f), "xb") as h:
            h.write(c if c is not None else p.as_bytes())
    return out


def safe(name):
    name = "".join(c for c in name.replace("\\", "/").split("/")[-1] if c.isprintable()).strip(". ")
    while len(name.encode()) > 150:
        stem, ext = os.path.splitext(name)
        name = (stem[:-1] + ext) if len(stem) > 1 else name[:-1]
    return name or "file"


# ------------------------------------------------------------------ links
def open_link(url):
    scheme, _, rest = url.partition(":")
    scheme = scheme.lower()
    mime = "x-scheme-handler/" + scheme
    kind = table.kind_of(mime)
    if scheme in ("http", "https", "about", "data", "blob"):
        return browse(url)
    a = handler(mime, kind if kind != "address" else None)
    if kind == "address":
        a = next((x for x in map(app, KINDS["address"]["own"].get(scheme, [])) if x), a)
    if kind == "mail":
        a = mail_target()
        return ask_mail(url) if not a else browse(mail_url(url, a)) if a in SERVICES else launch(app(a), [url])
    if a and not is_me(a.get_id()):
        return launch(a, [url])
    if kind == "torrent":
        return offer("torrents", T("Torrents need a program"), T("%1 loads what this link points to. It is free.", OFFERS["torrents"]["name"]), [url], kind, [button("copy", "Copy the link")])
    if kind == "remote":
        return offer("remote", T("Remote desktops need a program"), T("%1 connects to other computers. It is free.", OFFERS["remote"]["name"]), [url], kind)
    if kind == "share":
        if installed(OFFERS["shares"]):
            return launch(app(table.FILES) or handler("inode/directory"), [url])
        return offer("shares", T("Windows shares need one more part"), T("Then Files opens shared folders of other computers and network drives."), [url], kind)
    if w := web_version(scheme, url, rest):
        return browse(w)
    phone = scheme in ("tel", "sms", "callto", "sip", "facetime")
    if phone:
        n = up.unquote(rest).lstrip("/").split("?")[0].split(";")[0]
        number = re.fullmatch(r"[+\d][\d\s().\-/]*", n)
        if number and scheme != "sms" and (a := handler("x-scheme-handler/tel")):  # KDE Connect calls with the phone, but names tel: and sms: only
            return launch(a, ["tel:" + re.sub(r"[^+\d]", "", n)])
        t = T("This computer cannot call or write to phone numbers. Copy the number and use your phone.") if not number \
            else T("LocalSend can send the number to your phone. To call or write from here, KDE Connect is missing.") if localsend() \
            else T("No program here can pass the number to your phone. KDE Connect calls and writes with it, LocalSend sends the number there: neither is installed. Copy the number and use your phone.")
        r = new(kind, "call", T("%1", short(n)), t, copy=n)
        if number and localsend():
            r["buttons"] = [button("close", "Close"), button("copy", "Copy"), button("phone", "Send to your phone", main=True)]
    elif scheme in ("webcal", "webcals"):
        r = new(kind, "event", T("This is a calendar you can follow"), T("NexusOS can show its events: copy the address and paste it in Settings, Calendars. Or add it to your calendar on the web."), copy=url,
                rows=[[T("Address"), T("%1", short(url, 200))]])
        r["buttons"] = [button("close", "Close"), button("follow", "Add to Google Calendar"), button("calendars", "Copy and open Calendars", main=True)]
    else:
        r = new(kind, "link_off", T("No program for “%1” links", short(scheme, 20)), T("Install the program this link belongs to, or open its page in the browser."), copy=url, rows=[[T("Address"), T("%1", short(url, 200))]])
    r["uris"] = [url]
    r["buttons"] = r["buttons"] or [button("close", "Close"), button("copy", "Copy", main=True)]
    show(r)


def localsend():
    return shutil.which("localsend", path=HOME + "/.local/bin:" + os.environ.get("PATH", os.defpath))


def web_version(scheme, url, rest):
    """Links of chat and music programs that are not installed: the same thing in the browser."""
    p = up.urlsplit(url)
    q = {k.lower(): v[0] for k, v in up.parse_qs(p.query).items()}
    if "phone" in q:
        q["phone"] = re.sub(r"[^0-9]", "", q["phone"])  # both services want the digits alone; a "+" arrives here as a space
    e = lambda s: up.quote(s, safe="")
    if scheme in ("zoommtg", "zoomus") and re.fullmatch(r"\d{6,14}", q.get("confno", "")):
        host = p.hostname if p.hostname and re.fullmatch(r"([a-z0-9-]+\.)*(zoom\.(us|com)|zoomgov\.com)", p.hostname) else "zoom.us"
        return f"https://{host}/wc/join/{q['confno']}" + (f"?pwd={e(q['pwd'])}" if q.get("pwd") else "")
    if scheme == "msteams" and re.match(r"/(l|meet)/", rest):
        return "https://teams.microsoft.com" + rest
    if scheme == "msteams" and p.hostname in ("teams.microsoft.com", "teams.live.com", "teams.cloud.microsoft"):
        return "https:" + rest
    if scheme == "tg":
        if q.get("domain"): return f"https://t.me/{e(q['domain'])}" + (f"/{q['post']}" if q.get("post", "").isdecimal() else f"?start={e(q['start'])}" if q.get("start") else "")
        if q.get("phone"): return f"https://t.me/+{e(q['phone'])}"
        if q.get("invite"): return f"https://t.me/+{e(q['invite'])}"
    if scheme == "whatsapp" and q.get("phone"):
        return f"https://web.whatsapp.com/send?phone={e(q['phone'])}&text={e(q.get('text', ''))}"
    if scheme == "whatsapp" and q.get("text"):
        return f"https://web.whatsapp.com/send?text={e(q['text'])}"
    if scheme == "whatsapp" and p.hostname == "chat" and q.get("code"):  # the invitation to a group
        return "https://chat.whatsapp.com/" + e(q["code"])
    if scheme == "spotify" and re.fullmatch(r"(track|album|artist|playlist|episode|show|user):[A-Za-z0-9]+", rest):
        return "https://open.spotify.com/" + rest.replace(":", "/")
    if scheme == "geo" and (m := re.match(r"(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)", rest)):
        if float(m[1]) or float(m[2]) or not q.get("q"):
            return f"https://www.openstreetmap.org/?mlat={m[1]}&mlon={m[2]}#map=16/{m[1]}/{m[2]}"
    if scheme == "geo" and q.get("q"):
        return "https://www.openstreetmap.org/search?query=" + e(q["q"])
    if scheme == "maps":
        return "https://www.openstreetmap.org/search?query=" + e(q.get("q") or q.get("address") or up.unquote(rest).strip("/?"))
    if scheme == "feed":
        return url[5:] if rest.startswith("http") else "https:" + rest
    return None


def mail_target():
    """Where a mail link goes: a program (its desktop id), a page (gmail, ...) or "" for the question. Settings shows the same."""
    mine, chosen, a = conf().get("mail", ""), user_choice("x-scheme-handler/mailto"), handler("x-scheme-handler/mailto", "mail")
    if chosen and not is_me(chosen) and app(chosen):
        return chosen
    if mine in SERVICES:
        return mine
    return a.get_id() if a and (mine == "program" or not is_me(chosen)) else ""  # "Ask at the next link" also asks when a program is there


def mail_url(url, service):
    p = up.urlsplit(url.replace("#", "%23"))  # "Order #12" typed as it is: a mail link has no "#" part
    f = {"to": up.unquote(p.path), "cc": "", "bcc": "", "subject": "", "body": ""}
    for x in p.query.replace("&amp;", "&").split("&"):  # RFC 6068: "+" is a plus, not a space
        k, _, v = x.partition("=")
        k, v = up.unquote(k).lower(), up.unquote(v)
        if k in ("to", "cc", "bcc"):
            f[k] = ",".join(filter(None, [f[k], v]))
        elif k in f:
            f[k] = v
    f["body"] = f["body"].replace("\r\n", "\n").replace("\n", "\r\n")
    return SERVICES[service]["url"].format(mailto=up.quote(url, safe=""), **{k: up.quote(v[:6000], safe="") for k, v in f.items()})


def ask_mail(url):
    to = up.unquote(up.urlsplit(url).path)
    r = new("mail", "mail", T("Where do you write mail?"), T("Choose once. You can change it in Settings, Apps."), uris=[url], copy=to)
    r["choices"] = [["mail:" + k, T(v["name"])] for k, v in SERVICES.items()] + [["offer:mail", T("A mail program: Thunderbird")]]
    r["buttons"] = [button("close", "Not now")] + ([button("copy", "Copy the address")] if to else [])
    show(r)


# ------------------------------------------------------------------ buttons
def act(i, b):
    if os.path.isdir(RUN):  # pressed twice (double click, a key held down): the second one waits here and then finds the button gone
        fcntl.flock(lock := os.open(RUN, os.O_RDONLY), fcntl.LOCK_EX)
    r = load(i)
    if r is None:
        sys.exit("nexus-open: this window is gone")
    allowed = [x["id"] for x in r["buttons"]] + [c[0] for c in r.get("choices", [])]
    if b not in allowed or r.get("busy"):
        sys.exit("nexus-open: no such button")
    uris = r["uris"]
    done = lambda: close(i)
    if b == "close":
        done()
    elif b == "text":
        if r["kind"] == "table":
            remember(table="text")
        done(); edit(uris)
    elif b == "preview":
        done()
        shots = [p for p in [preview(gio().File.new_for_uri(u).get_path()) for u in uris] if p]
        a = handler("image/jpeg")
        if not shots or not a:
            return show(new("error", "image_not_supported", T("There is no preview in this picture"), T("Only a program for camera pictures can show it.")))
        launch(a, [gio().File.new_for_path(p).get_uri() for p in shots])
    elif b == "folder":
        done()
        subprocess.run(["gdbus", "call", "--session", "--dest", "org.freedesktop.FileManager1", "--object-path", "/org/freedesktop/FileManager1", "--method", "org.freedesktop.FileManager1.ShowItems", json.dumps(uris), ""], capture_output=True, timeout=10)
    elif b == "search":
        name = os.path.splitext(os.path.basename(local_path(uris[0])))[0]
        # "win" and the like only as a word of their own: WinSCP and winrar keep their names
        n = re.sub(r"(?i)[-_. ]?((setup|install(er)?)(?![a-z])|x64|x86(_64)?|win(32|64)|amd64|arm64|(?<![a-z])(win(dows)?|universal|macos|darwin)(?![a-z]))|[-_ ]v?\d+(\.\d+)+.*", " ", name)
        done(); browse("https://duckduckgo.com/?q=" + up.quote((re.sub(r"[-_\s]+", " ", n).strip() or name) + " for Linux"))
    elif b in ("network", "updates", "calendars"):
        if b == "calendars":
            copy(r["copy"])
        done(); subprocess.Popen(["qs", "-c", "nexus", "ipc", "call", "settings", "open", b], stdout=subprocess.DEVNULL, start_new_session=True)
    elif b == "copy":
        copy(r.get("copy") or uris[0])
        done()
    elif b == "phone":
        done()
        try:
            subprocess.Popen([localsend() or "localsend", "--text", r["copy"]], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        except OSError as e:
            show(new("error", "error", T("%1 could not start", "LocalSend"), T("Install it again or choose another program in Settings, Apps."), detail=str(e)))
    elif b.startswith("mail:"):
        remember(mail=b[5:]); done(); browse(mail_url(uris[0], b[5:]))
    elif b.startswith("offer:"):
        o = OFFERS[b[6:]]
        if r["kind"] == "mail" and uris[0].lower().startswith("mailto:"):
            remember(mail="program")
            if there := mail_target():
                done(); return launch(app(there), uris)
        done(); offer(b[6:], T("%1 is free", o["name"]), T("It reads and writes mail, and it keeps a calendar and contacts."), uris, r["kind"])
    elif b == "attachments":
        try:
            d = save_attachments(r)
        except OSError as e:
            r.update(note=T("The attachments could not be saved: %1", e.strerror or e)); save(r); return
        done(); launch(app(table.FILES) or handler("inode/directory"), [gio().File.new_for_path(d).get_uri()])
    elif b.startswith("web:") or b == "remind":
        import ics
        e = ics.events(ics.decode(read(local_path(uris[0]))))[0]
        n = ics.upcoming(e, dt.datetime.now(dt.timezone.utc))
        start = n if isinstance(n, dt.date) else e["start"]
        if b != "remind":
            # only Google takes the rule along; the others get one date, and that is the next one
            done(); browse(event_url(e, e["start"] if e["rule"] and b == "web:google" else start, b[4:])); return
        remind(r, e, start)
    elif b == "import:google":
        done(); browse("https://calendar.google.com/calendar/r/settings/export")
    elif b == "import:contacts":
        done(); browse("https://contacts.google.com/")
    elif b == "follow":
        done(); browse("https://calendar.google.com/calendar/r?cid=" + up.quote(re.sub(r"(?i)^webcals?:", "webcal:", uris[0]), safe=""))
    elif b == "run":
        run_program(r)
    elif b == "addapp":
        r["busy"] = True; r["pid"] = os.getpid(); save(r)
        os.close(lock)  # a large file takes a while, and the buttons of other windows wait for this
        add_app(r)
    elif b == "openapp":
        done()
        launch(app(appimage.PREFIX + r["app"] + ".desktop"), [])
    elif b == "removeapp":
        appimage.remove(r["app"]); done()
    elif b == "trash":
        done(); subprocess.run(["gio", "trash", "--", local_path(uris[0])], capture_output=True)
    elif b == "fuse":
        done(); offer("fuse", T("Install FUSE 2?"), T("With it, programs in one file start like any other. It is free and small."), uris, r["kind"])
    elif b in ("install", "installfile", "updateapp"):
        start_install(r, b)


def copy(text):
    """By its input: a list of 2000 contacts is too long for an argument."""
    subprocess.run(["wl-copy", "--type", "text/plain"], input=text.encode("utf-8", "replace"), timeout=5, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)


def remind(r, e, start):
    now = time.time()
    if e["allday"]:  # nine in the morning of that day, or the evening before when it is asked too late for that
        at = dt.datetime(start.year, start.month, start.day, 9).timestamp()
    else:
        at = start.timestamp() - 600
    if at <= now + 5:
        at = max(start.timestamp() if not e["allday"] else 0, now + 60)
    text = (e["title"] or fill(T("Event"))) + (f" ({short(e['place'], 60)})" if e["place"] else "")
    p = subprocess.run([REMINDER, "add", f"@{int(at)}", text], capture_output=True, text=True)
    if p.returncode:
        r.update(note=T("The reminder could not be set.")); save(r)
    else:
        close(r["id"])  # nexus-reminder says itself when it will ring


def run_program(r):
    path = local_path(r["uris"][0])
    try:
        os.chmod(path, os.stat(path).st_mode | 0o100)
        env = {**os.environ}
        if not appimage.have_fuse2():
            env["APPIMAGE_EXTRACT_AND_RUN"] = "1"  # older ones need FUSE 2, which is not installed
        with open(os.path.join(RUN, r["id"] + ".log"), "wb") as log:
            p = subprocess.Popen([path], env=env, cwd=HOME, start_new_session=True, stdin=subprocess.DEVNULL, stdout=log, stderr=log)
        r.update(busy=True, pid=os.getpid(), note=T("Starting…")); save(r)
        try:
            code = p.wait(4)
        except subprocess.TimeoutExpired:
            code = 0
    except OSError as e:
        code, reason = 1, e.strerror
        if e.errno in (1, 13, 30):
            r.update(busy=False, note=T("It could not start: this folder does not allow programs. Copy the file to your home folder first.")); save(r); return
    r["busy"] = False
    if code:
        r.update(title=T("The program stopped at once"), text=T("“%1” may be damaged or made for another kind of computer.", short(os.path.basename(path))), note=None, detail=tail(os.path.join(RUN, r["id"] + ".log")), buttons=[button("close", "Close", main=True)]); save(r)
    else:
        close(r["id"])


def tail(path, n=1500):
    try:
        with open(path, "rb") as f:
            return f.read()[-n:].decode("utf-8", "replace").strip()
    except OSError:
        return ""


def close(i):
    r = load(i)
    if r and not r.get("busy"):
        for x in (".json", ".log"):
            try:
                os.unlink(rpath(i)[:-5] + x)
            except OSError:
                pass


# ------------------------------------------------------------------ installing
# It runs as its own user unit: closing the window, or a restart of the shell, must not cut the package manager off.
UNIT = "nexus-open-install"


def start_install(r, b):
    r["resume"] = r["buttons"]
    r.update(busy=True, pid=os.getpid(), detail="", note=T("Waiting for your password…"))
    save(r)
    cmd = [sys.executable, "-I", os.path.realpath(__file__), b, r["id"]]
    p = subprocess.run(["systemd-run", "--user", "--quiet", "--collect", "--unit=" + UNIT, *cmd], capture_output=True, text=True)
    if p.returncode:
        r["busy"] = False
        r["note"] = T("Another program is being installed. Try again when it is finished.") if "exist" in p.stderr or "already" in p.stderr else T("The installation could not start.")
        r["detail"] = "" if "already" in p.stderr or "exist" in p.stderr else p.stderr.strip()
        save(r)


PACKAGE = r"[A-Za-z0-9@_+][A-Za-z0-9@._+-]*"


def get(package):
    """For the window "Install apps" (modules/ii/apps): it shows this request itself while it is open."""
    if not re.fullmatch(PACKAGE, package):
        sys.exit("nexus-open: bad package name")
    o = {"package": True, "name": package, "arch": [package], "ubuntu": [package], "ids": [], "memory": 0}
    r = new("get", "download", T("Install %1?", package), T("It is free and comes from the program source of this system."), package=o, buttons=[button("close", "Close"), button("install", "Try again", main=True)])
    r["id"] = hashlib.sha1(("get " + package).encode()).hexdigest()[:12]
    print(r["id"], flush=True)
    if (old := load(r["id"])) and old.get("busy") and working(old):
        return
    os.makedirs(RUN, mode=0o700, exist_ok=True)
    start_install(r, "install")


def install(i, file=False):
    r = load(i)
    if r is None:
        return
    r["pid"] = os.getpid()
    save(r)
    o = r.get("package") or OFFERS.get(r.get("offer", ""))
    be = backend()
    s = None if file else size(o)
    free = shutil.disk_usage("/").free
    if s and s[1] + s[0] + 500_000_000 > free:
        return fail(r, T("There is not enough room on the disk: %1 needed, %2 free.", mb(s[0] + s[1]), mb(free)))
    if subprocess.run([PKG, "is-busy"], capture_output=True).returncode == 0:
        return fail(r, T("The computer is installing something else. Try again when it is finished."))
    log = []
    cmd = [PKG, "gui-install-file", local_path(r["uris"][0])] if file else [PKG, "gui-install", *o[be]]
    p = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, text=True, errors="replace", env={**os.environ, "LC_ALL": "C.UTF-8"})
    stage = ""
    for l in p.stdout:
        log.append(l.rstrip()); del log[:-60]
        n = "Installing…" if re.search(r"(?i)^(\(\d+/\d+\) )?(installing|upgrading|Unpacking|Setting up|checking keys|checking package integrity)", l) else "Downloading…" if re.search(r"(?i)retriev|downloading|^Get:|resolving", l) else stage
        if n != stage and (c := load(i)):
            stage = n
            c["note"] = T(n); save(c)
    code = p.wait()
    text = "\n".join(log)
    r = load(i) or r
    if code == 0 and (file or installed(o)):
        r["busy"] = False
        if os.path.exists(rpath(i)):
            save(r); close(i)
        say(fill(T("The program is installed")) if file else fill(T("%1 is installed", o["name"])))
        return None if file or not r["uris"] or r.get("closed") else open_all(r["uris"])
    if code in (126, 127) and not re.search(r"(?i)error:", text):
        r.update(busy=False, note=T("Nothing was installed."), buttons=r.get("resume", r["buttons"]))
        return save(r) if os.path.exists(rpath(i)) else None
    if re.search(r"(?i)could not resolve|resolving timed out|temporary failure|network is unreachable|failed to connect|could not connect|no route", text):
        why = T("There is no internet connection. Nothing was installed.")
    elif re.search(r"(?i)404|target not found|unable to locate|no installation candidate|unable to fetch", text):
        why = T("The program list of this computer is too old. Install the updates first, then try again."); r["resume"] = [button("close", "Close"), button("updates", "Open Updates", main=True)]
    elif re.search(r"(?i)unable to lock|could not get lock", text):
        why = T("The computer is installing something else. Try again when it is finished.")
    elif re.search(r"(?i)no space|not enough free disk", text):
        why = T("There is not enough room on the disk.")
    else:
        why = T("It could not be installed. Nothing on this computer has changed.") if "conflict" in text or "signature" in text else T("It could not be installed.")
        r["detail"] = text[-1500:]
    fail(r, why)


def fail(r, why):
    r.update(busy=False, note=why, buttons=r.get("resume", r["buttons"]))
    if r.get("closed"):
        r["closed"] = False
        save(r); show(r)
    else:
        save(r)


def offers():
    out = {}
    from concurrent.futures import ThreadPoolExecutor
    keys = [c[0] for c in table.CATALOGUE]
    here_all = {k: installed(OFFERS[k]) for k in keys}
    with ThreadPoolExecutor(3) as pool:
        sizes = dict(zip(keys, pool.map(lambda k: None if here_all[k] else size(OFFERS[k]), keys)))
    for k, group, what in table.CATALOGUE:
        o, here, s = OFFERS[k], here_all[k], sizes[k]
        if not here and not s and any(sizes.values()):
            continue  # the package lists know the others but not this one: this system does not have it
        out[k] = {"group": group, "what": what, "name": o["name"], "installed": here, "download": mb(s[0]) if s else "", "disk": mb(s[1]) if s else "", "memory": o["memory"]}
    print(json.dumps(out))


def main(a):
    if not a or a[0] in ("-h", "--help"):
        print(__doc__)
    elif a[0] == "act" and len(a) == 3:
        act(a[1], a[2])
    elif a[0] == "close" and len(a) == 2:
        r = load(a[1])
        if r and r.get("busy"):  # goes on; the end is a notification, or this window again when it fails
            r["closed"] = True; save(r)
        else:
            close(a[1])
    elif a[0] in ("install", "installfile") and len(a) == 2:
        install(a[1], a[0] == "installfile")
    elif a[0] == "updateapp" and len(a) == 2:
        update_app(a[1])
    elif a[0] == "get" and len(a) == 2:
        get(a[1])
    elif a[0] == "apps" and a[1:] in ([], ["check"]):
        apps(len(a) == 2)
    elif a[0] == "app" and len(a) == 3 and a[1] in ("update", "remove"):
        app_window(a[1], a[2])
    elif a[0] == "offers" and len(a) == 1:
        offers()
    elif a[0] in ("offer", "start") and len(a) == 2 and a[1] in OFFERS:
        there = next(filter(None, map(app, OFFERS[a[1]]["ids"])), None)
        if a[0] == "start" and there:
            return launch(there, [])
        o = OFFERS[a[1]]
        offer(a[1], T("Install %1?", o["name"]), T("It is free and comes from the program source of this system."), [], "offer")
    elif a[0] == "mail" and len(a) == 1:
        print(mail_target())
    elif a[0] == "mail" and len(a) == 2 and (a[1] in SERVICES or a[1] == "ask"):
        remember(mail=a[1] if a[1] != "ask" else "")
    elif a[0] == "defaults" and len(a) == 1:
        sys.stdout.write(table.defaults())
    else:
        open_all(a[1:] if a[0] == "--" else a)


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except Exception:  # never a click without an answer; the reason is in the journal
        if sys.argv[1:2] not in (["offers"], ["defaults"], ["apps"]):
            show(new("error", "error", T("This could not be opened"), T("The file may be damaged.")))
        raise
